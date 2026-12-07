/* Copyright 2026 Daniel Campos Ramos. SPDX-License-Identifier: MIT */
#include "gpu-private.h"
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vulkan/vulkan.h>
#include <xf86drm.h>

static int has_extension(const VkExtensionProperties *extensions, uint32_t count, const char *name)
{
    for (uint32_t i = 0; i < count; i++)
        if (!strcmp(extensions[i].extensionName, name))
            return 1;
    return 0;
}

/* An instance with the window system surfaces of the session, so that Mesa's
 * device selection orders the GPUs as it does for the renderer. */
static VkInstance create_instance(void)
{
    uint32_t count = 0;
    if (vkEnumerateInstanceExtensionProperties(NULL, &count, NULL) != VK_SUCCESS)
        return VK_NULL_HANDLE;
    VkExtensionProperties *extensions = calloc(count ? count : 1, sizeof(*extensions));
    if (!extensions)
        return VK_NULL_HANDLE;
    if (vkEnumerateInstanceExtensionProperties(NULL, &count, extensions) != VK_SUCCESS) {
        free(extensions);
        return VK_NULL_HANDLE;
    }
    const char *enabled[3];
    uint32_t num_enabled = 0;
    if (has_extension(extensions, count, "VK_KHR_surface")) {
        enabled[num_enabled++] = "VK_KHR_surface";
        if (getenv("WAYLAND_DISPLAY") && has_extension(extensions, count, "VK_KHR_wayland_surface"))
            enabled[num_enabled++] = "VK_KHR_wayland_surface";
        if (getenv("DISPLAY") && has_extension(extensions, count, "VK_KHR_xcb_surface"))
            enabled[num_enabled++] = "VK_KHR_xcb_surface";
    }
    free(extensions);
    VkApplicationInfo app = { .sType = VK_STRUCTURE_TYPE_APPLICATION_INFO,
        .pApplicationName = "media-gpu-route", .apiVersion = VK_API_VERSION_1_2 };
    VkInstanceCreateInfo create = { .sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
        .pApplicationInfo = &app, .enabledExtensionCount = num_enabled, .ppEnabledExtensionNames = enabled };
    VkInstance instance;
    if (vkCreateInstance(&create, NULL, &instance) != VK_SUCCESS)
        return VK_NULL_HANDLE;
    return instance;
}

/* The hardware GPUs in the loader's order, with their render nodes; with
 * devices_out, the matching Vulkan physical devices too. */
static int list_routes(VkInstance instance, struct media_gpu_route **out, VkPhysicalDevice **devices_out)
{
    *out = NULL;
    if (devices_out)
        *devices_out = NULL;
    uint32_t count = 0;
    VkPhysicalDevice *devices = NULL;
    struct media_gpu_route *routes = NULL;
    VkPhysicalDevice *found_devices = NULL;
    int found = 0;
    if (vkEnumeratePhysicalDevices(instance, &count, NULL) != VK_SUCCESS || !count)
        goto done;
    devices = calloc(count, sizeof(*devices));
    routes = calloc(count, sizeof(*routes));
    found_devices = calloc(count, sizeof(*found_devices));
    if (!devices || !routes || !found_devices || vkEnumeratePhysicalDevices(instance, &count, devices) != VK_SUCCESS)
        goto done;
    for (uint32_t i = 0; i < count; i++) {
        VkPhysicalDeviceDrmPropertiesEXT drm = { .sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_DRM_PROPERTIES_EXT };
        VkPhysicalDeviceProperties2 properties = { .sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PROPERTIES_2, .pNext = &drm };
        vkGetPhysicalDeviceProperties2(devices[i], &properties);
        if (properties.properties.deviceType == VK_PHYSICAL_DEVICE_TYPE_CPU || !drm.hasRender)
            continue;
        drmDevicePtr device = NULL;
        dev_t id = makedev(drm.renderMajor, drm.renderMinor);
        if (drmGetDeviceFromDevId(id, 0, &device))
            continue;
        const char *node = device->available_nodes & (1 << DRM_NODE_RENDER) ? device->nodes[DRM_NODE_RENDER] : NULL;
        if (node && !access(node, R_OK | W_OK)) {
            found_devices[found] = devices[i];
            struct media_gpu_route *route = &routes[found++];
            route->vendor_id = properties.properties.vendorID;
            route->device_id = properties.properties.deviceID;
            route->drm_device = id;
            snprintf(route->render_node, sizeof(route->render_node), "%s", node);
            snprintf(route->name, sizeof(route->name), "%s", properties.properties.deviceName);
        }
        drmFreeDevice(&device);
    }
done:
    free(devices);
    if (!found) {
        free(routes);
        free(found_devices);
        return 0;
    }
    *out = routes;
    if (devices_out)
        *devices_out = found_devices;
    else
        free(found_devices);
    return found;
}

int media_gpu_routes(struct media_gpu_route **out)
{
    *out = NULL;
    VkInstance instance = create_instance();
    if (instance == VK_NULL_HANDLE)
        return 0;
    int found = list_routes(instance, out, NULL);
    vkDestroyInstance(instance, NULL);
    return found;
}

int media_gpu_route_default(struct media_gpu_route *route)
{
    if (!route)
        return 0;
    memset(route, 0, sizeof(*route));
    struct media_gpu_route *routes = NULL;
    int count = media_gpu_routes(&routes);
    if (count)
        *route = routes[0];
    free(routes);
    return count > 0;
}

int media_gpu_route_vulkan_import(const struct media_gpu_route *gpu)
{
    if (!gpu)
        return -1;
    VkInstance instance = create_instance();
    if (instance == VK_NULL_HANDLE)
        return -1;
    struct media_gpu_route *routes = NULL;
    VkPhysicalDevice *devices = NULL;
    int count = list_routes(instance, &routes, &devices);
    int result = -1;
    for (int i = 0; i < count; i++) {
        if (routes[i].drm_device != gpu->drm_device)
            continue;
        uint32_t num = 0;
        VkExtensionProperties *extensions = NULL;
        if (vkEnumerateDeviceExtensionProperties(devices[i], NULL, &num, NULL) == VK_SUCCESS
            && (extensions = calloc(num ? num : 1, sizeof(*extensions)))
            && vkEnumerateDeviceExtensionProperties(devices[i], NULL, &num, extensions) == VK_SUCCESS)
            result = has_extension(extensions, num, VK_EXT_EXTERNAL_MEMORY_DMA_BUF_EXTENSION_NAME)
                && has_extension(extensions, num, VK_EXT_IMAGE_DRM_FORMAT_MODIFIER_EXTENSION_NAME);
        free(extensions);
        break;
    }
    free(routes);
    free(devices);
    vkDestroyInstance(instance, NULL);
    return result;
}

/* Where players draw is the person's choice on the Graphics page (sparky-stereo-graphics): its command names
 * the render node players use now (the choice, or Automatic: the GPU measured best on the machine). A caller
 * that copies its pictures back decodes there, and on another GPU that can unless the person turned that off
 * (media_gpu_route_other_gpu). A caller that imports decoded surfaces keeps the graphics stack's order,
 * because its renderer draws on the GPU the program was started on, and the page's launch environment puts it
 * there. Nothing is written. A GPU chosen at launch (DRI_PRIME, a Vulkan device selection, an NVIDIA offload)
 * is more specific than the page and wins, and a computer without the page has nothing to ask. A page that
 * fails, answers nothing or names a GPU this program cannot open is said, and no other GPU is put in its place
 * (Daniel, 2026-11-01: "either it works or not and the user must know"). The page is asked at each choice, so a
 * new choice on the page reaches a running program's next video. */
static int page_installed(void)
{
    const char *path = getenv("PATH");
    if (!path || !*path)
        path = "/usr/local/bin:/usr/bin:/bin";
    while (*path) {
        size_t length = strcspn(path, ":");
        char candidate[1024];
        if (length && snprintf(candidate, sizeof(candidate), "%.*s/sparky-stereo-gpu-env", (int)length, path) < (int)sizeof(candidate)
            && !access(candidate, X_OK))
            return 1;
        path += length + (path[length] == ':');
    }
    return 0;
}

enum media_gpu_page media_gpu_route_prefer_graphics_page(struct media_gpu_route *routes, int count, char node[128], int *status)
{
    static const char *const launch_choice[] = { "DRI_PRIME", "MESA_VK_DEVICE_SELECT", "VK_LOADER_DRIVERS_SELECT", "__NV_PRIME_RENDER_OFFLOAD" };
    node[0] = '\0';
    *status = 0;
    for (size_t i = 0; i < sizeof(launch_choice) / sizeof(launch_choice[0]); i++)
        if (getenv(launch_choice[i]))
            return MEDIA_GPU_PAGE_NOT_ASKED;
    if (!page_installed())
        return MEDIA_GPU_PAGE_NOT_ASKED;
    /* its stderr is the program's: the page says itself why a choice cannot be used, in the person's language */
    FILE *answer = popen("sparky-stereo-gpu-env --category players --print render-node", "re");
    if (!answer) {
        *status = -1;
        return MEDIA_GPU_PAGE_FAILED;
    }
    if (!fgets(node, 128, answer))
        node[0] = '\0';
    int closed = pclose(answer);
    node[strcspn(node, "\n")] = '\0';
    if (closed != 0 || !node[0]) {
        *status = closed == -1 ? -1 : WIFEXITED(closed) ? WEXITSTATUS(closed) : 128 + WTERMSIG(closed);
        return MEDIA_GPU_PAGE_FAILED;
    }
    for (int i = 0; i < count; i++) {
        if (strcmp(routes[i].render_node, node))
            continue;
        struct media_gpu_route chosen = routes[i];
        memmove(&routes[1], &routes[0], (size_t)i * sizeof(*routes));
        routes[0] = chosen;
        return MEDIA_GPU_PAGE_NAMED;
    }
    return MEDIA_GPU_PAGE_NOT_FOUND;
}

static void say(char *text, size_t size, const char *message)
{
    if (text && size)
        snprintf(text, size, "%s", message);
}

static int launch_choice(void)
{
    return getenv("DRI_PRIME") || getenv("MESA_VK_DEVICE_SELECT") || getenv("VK_LOADER_DRIVERS_SELECT")
        || getenv("__NV_PRIME_RENDER_OFFLOAD");
}

/* Every GPU with a render node, from the kernel's sysfs (libdrm reads its files and opens no device), so that knowing
 * which GPU players use wakes no other GPU: a notebook's second GPU sleeps until something opens it, and Vulkan's
 * device list, which media_gpu_routes() takes, opens every GPU of the machine. */
int media_gpu_cards(struct media_gpu_card **out)
{
    *out = NULL;
    int total = drmGetDevices2(0, NULL, 0);
    if (total <= 0)
        return 0;
    drmDevicePtr *devices = calloc((size_t)total, sizeof(*devices));
    struct media_gpu_card *cards = calloc((size_t)total, sizeof(*cards));
    int found = 0;
    if (devices && cards && (total = drmGetDevices2(0, devices, total)) > 0) {
        for (int i = 0; i < total; i++) {
            const drmDevicePtr device = devices[i];
            struct stat node_stat;
            if (!(device->available_nodes & (1 << DRM_NODE_RENDER)))
                continue;
            const char *node = device->nodes[DRM_NODE_RENDER];
            if (stat(node, &node_stat) || !S_ISCHR(node_stat.st_mode) || access(node, R_OK | W_OK))
                continue;
            struct media_gpu_card *card = &cards[found++];
            card->route.drm_device = node_stat.st_rdev;
            snprintf(card->route.render_node, sizeof(card->route.render_node), "%s", node);
            if (device->bustype == DRM_BUS_PCI && device->businfo.pci && device->deviceinfo.pci) {
                card->pci = 1;
                card->domain = device->businfo.pci->domain;
                card->bus = device->businfo.pci->bus;
                card->dev = device->businfo.pci->dev;
                card->func = device->businfo.pci->func;
                card->route.vendor_id = device->deviceinfo.pci->vendor_id;
                card->route.device_id = device->deviceinfo.pci->device_id;
            }
        }
        drmFreeDevices(devices, total);
    }
    free(devices);
    if (!found) {
        free(cards);
        return 0;
    }
    *out = cards;
    return found;
}

/* A GPU named the ways Mesa reads DRI_PRIME and MESA_VK_DEVICE_SELECT: pci-DOMAIN_BUS_DEV_FN or VENDOR:DEVICE, in
 * hexadecimal, with Mesa's trailing "!" allowed. Its index, or -2. */
static int card_named(const struct media_gpu_card *cards, int count, const char *value)
{
    char tag[64];
    snprintf(tag, sizeof(tag), "%s", value);
    tag[strcspn(tag, "!")] = '\0';
    unsigned domain, bus, dev, func, vendor, device;
    char end;
    if (sscanf(tag, "pci-%x_%x_%x_%x%c", &domain, &bus, &dev, &func, &end) == 4) {
        for (int i = 0; i < count; i++)
            if (cards[i].pci && cards[i].domain == domain && cards[i].bus == bus && cards[i].dev == dev && cards[i].func == func)
                return i;
    } else if (sscanf(tag, "%x:%x%c", &vendor, &device, &end) == 2) {
        for (int i = 0; i < count; i++)
            if (cards[i].pci && cards[i].route.vendor_id == vendor && cards[i].route.device_id == device)
                return i;
    }
    return -2;
}

int media_gpu_launch_card(const struct media_gpu_card *cards, int count)
{
    if (!launch_choice())
        return -1;
    const char *prime = getenv("DRI_PRIME");
    if (prime)
        return card_named(cards, count, prime);
    const char *offload = getenv("__NV_PRIME_RENDER_OFFLOAD");
    if (offload) {
        /* NVIDIA's render offload names its GPU by an X provider; one NVIDIA GPU is the one it means */
        if (strcmp(offload, "1") || getenv("__NV_PRIME_RENDER_OFFLOAD_PROVIDER"))
            return -2;
        int index = -2;
        for (int i = 0; i < count; i++) {
            if (cards[i].route.vendor_id != 0x10de)
                continue;
            if (index >= 0)
                return -2;
            index = i;
        }
        return index;
    }
    const char *select = getenv("MESA_VK_DEVICE_SELECT");
    return select ? card_named(cards, count, select) : -2;
}

/* The GPU's name as the Graphics page shows it (its own words, 10 ms, no GPU opened); without the page, its PCI ids */
static void name_card(struct media_gpu_card *card)
{
    card->route.name[0] = '\0';
    if (card->pci && page_installed()) {
        char command[128];
        snprintf(command, sizeof(command), "sparky-stereo-gpu-env --choice pci-%04x:%02x:%02x.%x --print gpu 2>/dev/null",
                 card->domain, card->bus, card->dev, card->func);
        FILE *answer = popen(command, "re");
        if (answer) {
            if (!fgets(card->route.name, sizeof(card->route.name), answer))
                card->route.name[0] = '\0';
            pclose(answer);
            card->route.name[strcspn(card->route.name, "\n")] = '\0';
        }
    }
    if (!card->route.name[0] && card->pci)
        snprintf(card->route.name, sizeof(card->route.name), "PCI %04x:%04x", card->route.vendor_id, card->route.device_id);
    else if (!card->route.name[0])
        snprintf(card->route.name, sizeof(card->route.name), "%s", card->route.render_node);
}

int media_gpu_route_players_in(struct media_gpu_route *routes, int count, struct media_gpu_route *gpu, char *text, size_t size)
{
    say(text, size, "");
    memset(gpu, 0, sizeof(*gpu));
    if (count <= 0)
        return 0;
    char node[128], message[1024];
    int status;
    enum media_gpu_page page = media_gpu_route_prefer_graphics_page(routes, count, node, &status);
    if (page == MEDIA_GPU_PAGE_FAILED || page == MEDIA_GPU_PAGE_NOT_FOUND) {
        if (page == MEDIA_GPU_PAGE_FAILED)
            snprintf(message, sizeof(message), media_gpu_route_text(MEDIA_GPU_TEXT_PAGE_FAILED), status);
        else
            snprintf(message, sizeof(message), media_gpu_route_text(MEDIA_GPU_TEXT_NOT_FOUND), node);
        say(text, size, message);
        return -2;
    }
    /* nothing chosen at launch and no page: no GPU is the players', the caller keeps the window system's own */
    if (page == MEDIA_GPU_PAGE_NOT_ASKED && !launch_choice())
        return 0;
    *gpu = routes[0];
    return 1;
}

/* The players' GPU among the kernel's list: one a launch choice names, else the page's. Its index in CARDS; -1 when
 * none is chosen (no page and no launch choice); -2 when the page failed or named a GPU not here (TEXT says it); -3
 * when a launch choice names no single GPU, so the graphics stack's order decides. */
static int players_card(struct media_gpu_card *cards, int count, char *text, size_t size)
{
    int launched = media_gpu_launch_card(cards, count);
    if (launched >= 0)
        return launched;
    if (launched == -2)
        return -3;
    struct media_gpu_route *routes = calloc(count ? (size_t)count : 1, sizeof(*routes));
    if (!routes)
        return -1;
    for (int i = 0; i < count; i++)
        routes[i] = cards[i].route;
    char node[128], message[1024];
    int status;
    enum media_gpu_page page = media_gpu_route_prefer_graphics_page(routes, count, node, &status);
    const dev_t chosen = routes[0].drm_device;
    free(routes);
    if (page == MEDIA_GPU_PAGE_FAILED || page == MEDIA_GPU_PAGE_NOT_FOUND) {
        if (page == MEDIA_GPU_PAGE_FAILED)
            snprintf(message, sizeof(message), media_gpu_route_text(MEDIA_GPU_TEXT_PAGE_FAILED), status);
        else
            snprintf(message, sizeof(message), media_gpu_route_text(MEDIA_GPU_TEXT_NOT_FOUND), node);
        say(text, size, message);
        return -2;
    }
    for (int i = 0; page == MEDIA_GPU_PAGE_NAMED && i < count; i++)
        if (cards[i].route.drm_device == chosen)
            return i;
    return -1;
}

int media_gpu_route_players(struct media_gpu_route *gpu, char *text, size_t size)
{
    say(text, size, "");
    if (!gpu)
        return 0;
    memset(gpu, 0, sizeof(*gpu));
    struct media_gpu_card *cards = NULL;
    int count = media_gpu_cards(&cards);
    int index = count ? players_card(cards, count, text, size) : -1;
    int result;
    if (index >= 0) {
        name_card(&cards[index]);
        *gpu = cards[index].route;
        result = 1;
    } else if (index == -3) {
        /* a launch choice that names no single GPU (DRI_PRIME=1): the graphics stack's own order, which asks every GPU */
        struct media_gpu_route *routes = NULL;
        int listed = media_gpu_routes(&routes);
        result = media_gpu_route_players_in(routes, listed, gpu, text, size);
        free(routes);
    } else {
        result = index == -2 ? -2 : 0;
    }
    free(cards);
    return result;
}

static int supports(const struct media_gpu_video *video, const struct media_gpu_route *route, struct media_gpu_decoder *candidate)
{
    candidate->gpu = *route;
    int answer;
    if (route->vendor_id == 0x10de) {
        candidate->backend = MEDIA_GPU_CUDA;
        answer = media_gpu_cuda_supports(video, route, candidate->device);
    } else {
        candidate->backend = MEDIA_GPU_VAAPI;
        snprintf(candidate->device, sizeof(candidate->device), "%s", route->render_node);
        answer = media_gpu_vaapi_supports(video, route);
    }
    /* no hardware profile of the GPU's interface matches the video: it cannot decode it, which is not a driver that
     * did not answer; with no GPU that decodes it, "No GPU of this computer can decode ..." is said once (0.2.11) */
    return answer == MEDIA_GPU_NO_PROFILE ? 0 : answer;
}

/* No GPU of this computer decodes the video in hardware: said, naming its codec (0.2.6) */
static int no_gpu(const struct media_gpu_video *video, char *text, size_t size, int *none)
{
    char message[1024];
    snprintf(message, sizeof(message), media_gpu_route_text(MEDIA_GPU_TEXT_NO_GPU), media_gpu_codec_name(video->codec));
    say(text, size, message);
    if (none)
        *none = 1;
    return 0;
}

static int decoder_said(const struct media_gpu_video *video, enum media_gpu_frames frames,
                        struct media_gpu_decoder *decoder, char *text, size_t size, int *none)
{
    say(text, size, "");
    if (none)
        *none = 0;
    if (!video || !decoder)
        return -1;
    memset(decoder, 0, sizeof(*decoder));
    /* Copying every picture back is the person's choice, or the machine's
     * measured record: it costs more than software decoding on some GPUs. */
    if (frames != MEDIA_GPU_FRAMES_IMPORT && !media_gpu_route_copy_back())
        return 0;
    if (video->codec == MEDIA_GPU_CODEC_UNKNOWN || video->bits <= 0
        || video->width <= 0 || video->height <= 0)
        return -1;
    if (video->rgb || video->components != 3 || video->bits < 8 || video->bits > 12)
        return no_gpu(video, text, size, none);
    char message[1024];
    {
        /* The players' GPU is found without opening any GPU and asked first; another GPU is opened only when it
         * cannot decode the video and the person allows Decode on another GPU (0.2.5): a film the players' GPU
         * decodes wakes no other GPU. Since 0.2.7 a caller that imports the decoded surfaces asks the same way: its
         * renderer is on the players' GPU, which the session started it on (Qt Multimedia's players had every GPU
         * opened through the graphics stack's list, media_gpu_routes). */
        struct media_gpu_card *cards = NULL;
        int count = media_gpu_cards(&cards);
        int index = players_card(cards, count, text, size);
        if (index == -2) {
            free(cards);
            return -2;
        }
        if (index >= 0) {
            struct media_gpu_card players = cards[index];
            free(cards);
            name_card(&players);
            struct media_gpu_decoder candidate;
            memset(&candidate, 0, sizeof(candidate));
            int supported = supports(video, &players.route, &candidate);
            if (supported > 0) {
                *decoder = candidate;
                return 1;
            }
            if (!media_gpu_route_other_gpu()) {
                snprintf(message, sizeof(message), media_gpu_route_text(supported == 0 ? MEDIA_GPU_TEXT_CANNOT_DECODE : MEDIA_GPU_TEXT_UNKNOWN),
                         players.route.name);
                say(text, size, message);
                /* a driver that does not answer is never taken for "decodes it", nor for another GPU's turn */
                return supported == 0 ? 0 : -2;
            }
            /* another GPU's surfaces cannot be imported by a renderer on the players' GPU: they are copied, which
             * the person may have turned off (0.2.7) */
            if (frames == MEDIA_GPU_FRAMES_IMPORT && !media_gpu_route_copy_back()) {
                say(text, size, media_gpu_route_copy_back_off_text());
                return 0;
            }
            /* the other GPUs from the kernel's list too (0.2.11): the graphics stack's list hides them where the launch
             * environment selects one driver (players on NVIDIA carry VK_LOADER_DRIVERS_SELECT=*nvidia*), so another GPU
             * that could decode the video was never asked; each is opened only now, when the players' GPU cannot */
            struct media_gpu_card *others = NULL;
            int listed = media_gpu_cards(&others);
            int unknown = supported < 0;
            /* on -1 the answer names the GPU whose driver did not answer, the players' first (0.2.10) */
            struct media_gpu_route unanswered = players.route;
            for (int i = 0; i < listed; i++) {
                if (others[i].route.drm_device == players.route.drm_device)
                    continue;
                memset(&candidate, 0, sizeof(candidate));
                int other = supports(video, &others[i].route, &candidate);
                if (other > 0) {
                    name_card(&others[i]);
                    candidate.gpu = others[i].route;
                    *decoder = candidate;
                    snprintf(message, sizeof(message), media_gpu_route_text(MEDIA_GPU_TEXT_OTHER_GPU), others[i].route.name);
                    say(text, size, message);
                    free(others);
                    return 1;
                }
                if (other < 0 && !unknown) {
                    name_card(&others[i]);
                    unanswered = others[i].route;
                }
                unknown |= other < 0;
            }
            free(others);
            if (unknown) {
                memset(decoder, 0, sizeof(*decoder));
                decoder->gpu = unanswered;
                return -1;
            }
            return no_gpu(video, text, size, none);
        }
        free(cards);
        /* none chosen (no page, no launch choice), or a launch choice Mesa's own order resolves: that order */
    }
    struct media_gpu_route *routes = NULL;
    int count = media_gpu_routes(&routes);
    int unknown = 0;
    for (int i = 0; i < count; i++) {
        struct media_gpu_decoder candidate;
        memset(&candidate, 0, sizeof(candidate));
        int supported = supports(video, &routes[i], &candidate);
        if (supported > 0) {
            *decoder = candidate;
            free(routes);
            return 1;
        }
        /* on -1 the answer names the first GPU whose driver did not answer; none when no GPU is listed (0.2.10) */
        if (supported < 0 && !unknown)
            decoder->gpu = routes[i];
        unknown |= supported < 0;
    }
    free(routes);
    return unknown || !count ? -1 : no_gpu(video, text, size, none);
}

int media_gpu_route_unanswered_text(const struct media_gpu_decoder *answer, char *text, size_t size, int *once)
{
    if (once)
        *once = 0;
    if (answer == NULL || text == NULL || size == 0)
        return 0;
    text[0] = '\0';
    if (answer->gpu.name[0] == '\0') {
        snprintf(text, size, "%s", media_gpu_route_text(MEDIA_GPU_TEXT_NO_DECODER));
        if (once)
            *once = 1;
        return (int)strlen(text);
    }
    /* the players' GPU, as the decoder's choice asks it (a launch choice, else the Graphics page): its own sentence */
    struct media_gpu_card *cards = NULL;
    int count = media_gpu_cards(&cards);
    char said[1024];
    int players = count > 0 ? players_card(cards, count, said, sizeof(said)) : -1;
    int is_players = players >= 0 && cards[players].route.drm_device == answer->gpu.drm_device;
    free(cards);
    snprintf(text, size, media_gpu_route_text(is_players ? MEDIA_GPU_TEXT_UNKNOWN : MEDIA_GPU_TEXT_NOT_ANSWERED),
             answer->gpu.name);
    return (int)strlen(text);
}

int media_gpu_route_gpus(uint32_t vendor_id)
{
    struct media_gpu_card *cards = NULL;
    int count = media_gpu_cards(&cards);
    int found = 0;
    for (int i = 0; i < count; i++)
        found += !vendor_id || cards[i].route.vendor_id == vendor_id;
    free(cards);
    return found;
}

int media_gpu_route_other_gpu_name(uint32_t vendor_id, char *name, size_t size)
{
    if (name == NULL || size == 0)
        return 0;
    name[0] = '\0';
    struct media_gpu_card *cards = NULL;
    int count = media_gpu_cards(&cards);
    char said[1024];
    /* the players' GPU, as the decoder's choice asks it (a launch choice, else the Graphics page); none known: any */
    int players = count > 0 ? players_card(cards, count, said, sizeof(said)) : -1;
    for (int i = 0; i < count; i++) {
        if (i == players || (vendor_id && cards[i].route.vendor_id != vendor_id))
            continue;
        name_card(&cards[i]);
        if (cards[i].route.name[0]) {
            snprintf(name, size, "%s", cards[i].route.name);
            break;
        }
    }
    free(cards);
    return name[0] != '\0';
}

int media_gpu_route_decoder_said(const struct media_gpu_video *video, enum media_gpu_frames frames,
                                 struct media_gpu_decoder *decoder, char *text, size_t size)
{
    return decoder_said(video, frames, decoder, text, size, NULL);
}

int media_gpu_route_decoder_told(const struct media_gpu_video *video, enum media_gpu_frames frames,
                                 struct media_gpu_decoder *decoder, char *text, size_t size, int *none)
{
    return decoder_said(video, frames, decoder, text, size, none);
}

int media_gpu_route_decoder_frames(const struct media_gpu_video *video, enum media_gpu_frames frames,
                                   struct media_gpu_decoder *decoder)
{
    /* the 0.2 callers (MLT, VLC) take another GPU on -1: when the GPU chosen for players cannot be resolved they
     * get software, and the reason goes where the program keeps its messages */
    char text[1024];
    int result = media_gpu_route_decoder_said(video, frames, decoder, text, sizeof(text));
    if (text[0])
        fprintf(stderr, "media-gpu-route: %s\n", text);
    return result == -2 ? 0 : result;
}

int media_gpu_route_decoder(const struct media_gpu_video *video, struct media_gpu_decoder *decoder)
{
    return media_gpu_route_decoder_frames(video, MEDIA_GPU_FRAMES_COPY, decoder);
}
