/* The DRM format modifiers a graphics card is offered with, as each side of the desktop sees them: Vulkan
 * (VkDrmFormatModifierPropertiesListEXT), EGL (eglQueryDmaBufModifiersEXT) and the kernel's planes (IN_FORMATS).
 * A compositor and a program share a tiled picture only through a modifier in both lists, and the screen shows it without a
 * copy only when a plane lists it too, so a wrong list costs a copy, a refused import or a garbled picture.
 * Usage: modifier-lists [--only vulkan|egl|planes]... NODE      NODE is a render node such as /dev/dri/renderD128, or
 * "software" for llvmpipe and lavapipe, which have no node (and no planes).
 * Every list is printed in the order the driver gives it, by number and name. The planes are read from the card node of the
 * same device; when no program holds the card this one gives the right to set modes back at once, and it never sets one.
 * Exit 0 when every route asked for gave lists, 2 when one did not, with the reason of each on its own line, 64 for a wrong
 * command line. Needs libvulkan.so.1, libEGL.so.1 and libdrm.so.2 to run, nothing else.
 * Build: cc -O2 -Wall -Wextra -Werror -o modifier-lists modifier-lists.c $(pkg-config --cflags libdrm) -lvulkan -lEGL -ldrm
 * Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License. */
#include <errno.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <unistd.h>
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <drm_fourcc.h>
#include <vulkan/vulkan.h>
#include <xf86drm.h>
#include <xf86drmMode.h>

static const struct {
    uint32_t fourcc;
    VkFormat vulkan;
} formats[] = {
    {DRM_FORMAT_XRGB8888, VK_FORMAT_B8G8R8A8_UNORM},
    {DRM_FORMAT_ARGB8888, VK_FORMAT_B8G8R8A8_UNORM},
    {DRM_FORMAT_XBGR8888, VK_FORMAT_R8G8B8A8_UNORM},
    {DRM_FORMAT_ABGR8888, VK_FORMAT_R8G8B8A8_UNORM},
    {DRM_FORMAT_XRGB2101010, VK_FORMAT_A2R10G10B10_UNORM_PACK32},
    {DRM_FORMAT_ARGB2101010, VK_FORMAT_A2R10G10B10_UNORM_PACK32},
    {DRM_FORMAT_XBGR2101010, VK_FORMAT_A2B10G10R10_UNORM_PACK32},
    {DRM_FORMAT_ABGR2101010, VK_FORMAT_A2B10G10R10_UNORM_PACK32},
    {DRM_FORMAT_NV12, VK_FORMAT_G8_B8R8_2PLANE_420_UNORM},
    {DRM_FORMAT_P010, VK_FORMAT_G10X6_B10X6R10X6_2PLANE_420_UNORM_3PACK16},
};
#define FORMATS (sizeof formats / sizeof *formats)

static int absent(const char *route, const char *why, ...)
{
    va_list args;
    va_start(args, why);
    printf("%s: ABSENT: ", route);
    vprintf(why, args);
    printf("\n");
    va_end(args);
    return 2;
}

static void print_fourcc(uint32_t f)
{
    printf("  %c%c%c%c", f & 0xff, f >> 8 & 0xff, f >> 16 & 0xff, f >> 24 & 0xff);
}

/* The layouts of AMD cards before GFX9, by include/uapi/drm/drm_fourcc.h (Linux 7.0 and newer): libdrm names only GFX9 and up */
static int print_gfx6(uint64_t m)
{
    if (m >> 56 != DRM_FORMAT_MOD_VENDOR_AMD || (m & 0xff) != 0)
        return 0;
    unsigned tile = m >> 8 & 0x1f, micro = m >> 14 & 7;
    printf("AMD GFX6-8 %s %s%s", tile == 2 ? "1D_TILED_THIN1" : tile == 4 ? "2D_TILED_THIN1" : "tile mode ?",
           micro == 0 ? "display" : micro == 1 ? "thin" : "micro tile ?", m >> 13 & 1 ? " DCC" : "");
    if (tile == 4)
        printf(" (pipes %u, tile split %u, bank %u x %u, aspect %u, banks %u)", (unsigned)(m >> 17 & 0x1f),
               (unsigned)(m >> 22 & 7), (unsigned)(m >> 25 & 3), (unsigned)(m >> 27 & 3), (unsigned)(m >> 29 & 3),
               (unsigned)(m >> 31 & 3));
    return 1;
}

static void print_modifier(uint64_t m, const char *more)
{
    printf("    0x%016llx  ", (unsigned long long)m);
    if (!print_gfx6(m)) {
        char *vendor = drmGetFormatModifierVendor(m), *name = drmGetFormatModifierName(m);
        printf("%s%s%s", vendor ? vendor : "", vendor ? " " : "", name ? name : "(no name in libdrm)");
        free(vendor);
        free(name);
    }
    printf("%s\n", more);
}

/* the number the kernel gave the node, 0 for "software" */
static int vulkan_lists(const char *node, dev_t dev)
{
    const char *route = "vulkan";
    VkApplicationInfo app = {.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO, .apiVersion = VK_API_VERSION_1_1};
    VkInstanceCreateInfo info = {.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app};
    VkInstance instance;
    VkResult r = vkCreateInstance(&info, NULL, &instance);
    if (r)
        return absent(route, "vkCreateInstance returned %d", r);
    VkPhysicalDevice gpus[16], gpu = VK_NULL_HANDLE;
    uint32_t count = 16;
    r = vkEnumeratePhysicalDevices(instance, &count, gpus);
    if (r < 0)
        return absent(route, "vkEnumeratePhysicalDevices returned %d", r);
    VkPhysicalDeviceDriverProperties driver;
    VkPhysicalDeviceProperties2 props;
    int listed = 0;
    for (uint32_t i = 0; i < count && !gpu; i++) {
        static VkExtensionProperties ext[1024];
        uint32_t n = 1024;
        int has_drm = 0, has_modifiers = 0;
        if (vkEnumerateDeviceExtensionProperties(gpus[i], NULL, &n, ext) < 0)
            continue;
        for (uint32_t e = 0; e < n; e++) {
            has_drm |= !strcmp(ext[e].extensionName, VK_EXT_PHYSICAL_DEVICE_DRM_EXTENSION_NAME);
            has_modifiers |= !strcmp(ext[e].extensionName, VK_EXT_IMAGE_DRM_FORMAT_MODIFIER_EXTENSION_NAME);
        }
        VkPhysicalDeviceDrmPropertiesEXT drm = {.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_DRM_PROPERTIES_EXT};
        driver = (VkPhysicalDeviceDriverProperties){.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_DRIVER_PROPERTIES,
                                                    .pNext = has_drm ? &drm : NULL};
        props = (VkPhysicalDeviceProperties2){.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PROPERTIES_2, .pNext = &driver};
        vkGetPhysicalDeviceProperties2(gpus[i], &props);
        int same = dev ? has_drm && drm.hasRender && (dev_t)makedev(drm.renderMajor, drm.renderMinor) == dev
                       : props.properties.deviceType == VK_PHYSICAL_DEVICE_TYPE_CPU;
        if (!same)
            continue;
        gpu = gpus[i];
        if (!has_modifiers)
            return absent(route, "%s (%s %s) does not offer VK_EXT_image_drm_format_modifier", props.properties.deviceName,
                          driver.driverName, driver.driverInfo);
    }
    if (!gpu)
        return absent(route, "none of the %u Vulkan devices is %s", count, node);
    printf("vulkan: %s, driver %s %s\n", props.properties.deviceName, driver.driverName, driver.driverInfo);
    for (size_t f = 0; f < FORMATS; f++) {
        VkDrmFormatModifierPropertiesListEXT list = {.sType = VK_STRUCTURE_TYPE_DRM_FORMAT_MODIFIER_PROPERTIES_LIST_EXT};
        VkFormatProperties2 fp = {.sType = VK_STRUCTURE_TYPE_FORMAT_PROPERTIES_2, .pNext = &list};
        vkGetPhysicalDeviceFormatProperties2(gpu, formats[f].vulkan, &fp);
        VkDrmFormatModifierPropertiesEXT mods[256];
        if (list.drmFormatModifierCount > 256)
            list.drmFormatModifierCount = 256;
        list.pDrmFormatModifierProperties = mods;
        vkGetPhysicalDeviceFormatProperties2(gpu, formats[f].vulkan, &fp);
        print_fourcc(formats[f].fourcc);
        printf(" (VkFormat %d): %u modifiers\n", formats[f].vulkan, list.drmFormatModifierCount);
        for (uint32_t i = 0; i < list.drmFormatModifierCount; i++) {
            char more[64];
            snprintf(more, sizeof more, "  [planes %u, features 0x%x]", mods[i].drmFormatModifierPlaneCount,
                     mods[i].drmFormatModifierTilingFeatures);
            print_modifier(mods[i].drmFormatModifier, more);
            listed++;
        }
    }
    vkDestroyInstance(instance, NULL);
    return listed ? 0 : absent(route, "no format of the list has a modifier");
}

static int egl_lists(const char *node, dev_t dev)
{
    const char *route = "egl", *client = eglQueryString(EGL_NO_DISPLAY, EGL_EXTENSIONS);
    if (!client || !strstr(client, "EGL_EXT_device_enumeration") || !strstr(client, "EGL_EXT_platform_device"))
        return absent(route, "libEGL does not enumerate devices");
    PFNEGLQUERYDEVICESEXTPROC devices_of = (PFNEGLQUERYDEVICESEXTPROC)eglGetProcAddress("eglQueryDevicesEXT");
    PFNEGLQUERYDEVICESTRINGEXTPROC string_of = (PFNEGLQUERYDEVICESTRINGEXTPROC)eglGetProcAddress("eglQueryDeviceStringEXT");
    PFNEGLGETPLATFORMDISPLAYEXTPROC display_of =
        (PFNEGLGETPLATFORMDISPLAYEXTPROC)eglGetProcAddress("eglGetPlatformDisplayEXT");
    EGLDeviceEXT devices[32], device = NULL;
    EGLint count = 0;
    if (!devices_of(32, devices, &count))
        return absent(route, "eglQueryDevicesEXT failed with 0x%x", eglGetError());
    for (EGLint i = 0; i < count && !device; i++) {
        const char *ext = string_of(devices[i], EGL_EXTENSIONS);
        if (!ext)
            continue;
        if (!dev) {
            if (strstr(ext, "EGL_MESA_device_software"))
                device = devices[i];
            continue;
        }
        const char *path = strstr(ext, "EGL_EXT_device_drm_render_node")
                               ? string_of(devices[i], EGL_DRM_RENDER_NODE_FILE_EXT) : NULL;
        struct stat st;
        if (path && !stat(path, &st) && st.st_rdev == dev)
            device = devices[i];
    }
    if (!device)
        return absent(route, "none of the %d EGL devices is %s", count, node);
    EGLDisplay display = display_of(EGL_PLATFORM_DEVICE_EXT, device, NULL);
    if (!display || !eglInitialize(display, NULL, NULL))
        return absent(route, "eglInitialize failed on %s with 0x%x", node, eglGetError());
    const char *ext = eglQueryString(display, EGL_EXTENSIONS);
    if (!ext || !strstr(ext, "EGL_EXT_image_dma_buf_import_modifiers"))
        return absent(route, "%s does not offer EGL_EXT_image_dma_buf_import_modifiers", eglQueryString(display, EGL_VENDOR));
    PFNEGLQUERYDMABUFMODIFIERSEXTPROC modifiers_of =
        (PFNEGLQUERYDMABUFMODIFIERSEXTPROC)eglGetProcAddress("eglQueryDmaBufModifiersEXT");
    PFNEGLQUERYDMABUFFORMATSEXTPROC formats_of =
        (PFNEGLQUERYDMABUFFORMATSEXTPROC)eglGetProcAddress("eglQueryDmaBufFormatsEXT");
    EGLint known[1024], known_count = 0;
    if (!formats_of(display, 1024, known, &known_count))
        return absent(route, "eglQueryDmaBufFormatsEXT failed with 0x%x", eglGetError());
    printf("egl: %s, %s\n", eglQueryString(display, EGL_VENDOR), eglQueryString(display, EGL_VERSION));
    int listed = 0;
    for (size_t f = 0; f < FORMATS; f++) {
        print_fourcc(formats[f].fourcc);
        int found = 0;
        for (EGLint i = 0; i < known_count; i++)
            found |= (uint32_t)known[i] == formats[f].fourcc;
        if (!found) {
            printf(": not imported\n");
            continue;
        }
        EGLuint64KHR mods[256];
        EGLBoolean external[256];
        EGLint n = 0;
        if (!modifiers_of(display, (EGLint)formats[f].fourcc, 256, mods, external, &n)) {
            printf(": eglQueryDmaBufModifiersEXT failed with 0x%x\n", eglGetError());
            continue;
        }
        printf(": %d modifiers%s\n", n, n ? "" : " (imported without a modifier only)");
        for (EGLint i = 0; i < n; i++)
            print_modifier(mods[i], external[i] ? "  [external only]" : "");
        listed += n;
    }
    eglTerminate(display);
    return listed ? 0 : absent(route, "no format of the list has a modifier: this card shares pictures without modifiers");
}

static int plane_lists(const char *node)
{
    const char *route = "planes";
    int fd = open(node, O_RDWR | O_CLOEXEC);
    if (fd < 0)
        return absent(route, "%s: %s", node, strerror(errno));
    drmDevicePtr device = NULL;
    int r = drmGetDevice2(fd, 0, &device);
    close(fd);
    if (r || !(device->available_nodes & 1 << DRM_NODE_PRIMARY))
        return absent(route, "%s has no card node beside it", node);
    const char *card = device->nodes[DRM_NODE_PRIMARY];
    fd = open(card, O_RDWR | O_CLOEXEC);
    if (fd < 0)
        return absent(route, "%s: %s (the card node opens for the person at the machine and for the group video)", card,
                      strerror(errno));
    /* the first to open a card nobody holds becomes its master */
    if (drmIsMaster(fd))
        drmDropMaster(fd);
    drmSetClientCap(fd, DRM_CLIENT_CAP_UNIVERSAL_PLANES, 1);
    drmModePlaneResPtr planes = drmModeGetPlaneResources(fd);
    if (!planes || !planes->count_planes) {
        close(fd);
        return absent(route, "%s lists no planes", card);
    }
    uint64_t cap = 0;
    drmGetCap(fd, DRM_CAP_ADDFB2_MODIFIERS, &cap);
    printf("planes: %s, %u planes, framebuffers with modifiers: %s\n", card, planes->count_planes, cap ? "yes" : "no");
    int listed = 0;
    uint32_t last_blob = 0;
    for (uint32_t p = 0; p < planes->count_planes; p++) {
        drmModeObjectPropertiesPtr props = drmModeObjectGetProperties(fd, planes->planes[p], DRM_MODE_OBJECT_PLANE);
        uint32_t blob_id = 0;
        const char *type = "?";
        for (uint32_t i = 0; props && i < props->count_props; i++) {
            drmModePropertyPtr prop = drmModeGetProperty(fd, props->props[i]);
            if (prop && !strcmp(prop->name, "IN_FORMATS"))
                blob_id = props->prop_values[i];
            if (prop && !strcmp(prop->name, "type"))
                type = props->prop_values[i] == DRM_PLANE_TYPE_PRIMARY ? "primary"
                       : props->prop_values[i] == DRM_PLANE_TYPE_CURSOR ? "cursor" : "overlay";
            drmModeFreeProperty(prop);
        }
        drmModeFreeObjectProperties(props);
        printf("  plane %u (%s): ", planes->planes[p], type);
        drmModePropertyBlobPtr blob = blob_id ? drmModeGetPropertyBlob(fd, blob_id) : NULL;
        if (!blob) {
            printf("no IN_FORMATS: only framebuffers without a modifier\n");
            continue;
        }
        if (blob_id == last_blob) {
            printf("the same lists as the plane before\n");
            drmModeFreePropertyBlob(blob);
            continue;
        }
        last_blob = blob_id;
        const struct drm_format_modifier_blob *b = blob->data;
        const uint32_t *fourccs = (const void *)((const char *)b + b->formats_offset);
        const struct drm_format_modifier *mods = (const void *)((const char *)b + b->modifiers_offset);
        printf("%u formats, %u modifiers\n", b->count_formats, b->count_modifiers);
        for (size_t f = 0; f < FORMATS; f++) {
            uint32_t at = 0;
            while (at < b->count_formats && fourccs[at] != formats[f].fourcc)
                at++;
            print_fourcc(formats[f].fourcc);
            if (at == b->count_formats) {
                printf(": not shown by this plane\n");
                continue;
            }
            printf(":\n");
            for (uint32_t m = 0; m < b->count_modifiers; m++)
                if (at >= mods[m].offset && at < mods[m].offset + 64 && mods[m].formats >> (at - mods[m].offset) & 1) {
                    print_modifier(mods[m].modifier, "");
                    listed++;
                }
        }
        drmModeFreePropertyBlob(blob);
    }
    close(fd);
    return listed ? 0 : absent(route, "no plane of %s lists a modifier: the kernel shows framebuffers without one", card);
}

int main(int argc, char **argv)
{
    static const char *const names[3] = {"vulkan", "egl", "planes"};
    int want[3] = {0}, only = 0, i = 1, code = 0;
    for (; i + 1 < argc && !strcmp(argv[i], "--only"); i += 2) {
        int r = 0;
        while (r < 3 && strcmp(argv[i + 1], names[r]))
            r++;
        if (r == 3)
            break;
        want[r] = only = 1;
    }
    if (i + 1 != argc || argv[i][0] == '-') {
        fprintf(stderr, "usage: modifier-lists [--only vulkan|egl|planes]... NODE|software\n");
        return 64;
    }
    const char *node = argv[i];
    dev_t dev = 0;
    if (strcmp(node, "software")) {
        struct stat st;
        if (stat(node, &st)) {
            printf("%s: ABSENT: %s\n", node, strerror(errno));
            return 2;
        }
        if (!S_ISCHR(st.st_mode)) {
            printf("%s: ABSENT: not a device node\n", node);
            return 2;
        }
        dev = st.st_rdev;
    }
    setvbuf(stdout, NULL, _IOLBF, 0);
    if (!only || want[0])
        code |= vulkan_lists(node, dev);
    if (!only || want[1])
        code |= egl_lists(node, dev);
    if (!only || want[2])
        code |= dev ? plane_lists(node) : absent("planes", "software has no planes");
    return code;
}
