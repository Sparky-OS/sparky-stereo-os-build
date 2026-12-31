/* A program that submits before its anti-lag sleep keeps its frame rate: the sleep is not measured as GPU work.
 * Each frame submits a copy, calls vkAntiLagUpdateAMD (which sleeps), submits another copy and presents. The first copy goes
 * to a compute queue that runs beside the graphics queue where the device has one, so it starts while the frame before is
 * still drawn, and the sleep stands between the two copies. A layer that takes the frame time from the start of the first
 * submission to the end of the last one measures the sleep and that overlap too, sleeps longer the next time, and the frames
 * grow to its limit of 100 ms. The same loop without the extension's call is the measure: a runaway is a frame that takes more
 * than LIMIT times as long and at least RUNAWAY. Frames of a few milliseconds on a busy processor vary by more than LIMIT
 * on their own, and a layer that sleeps correctly adds a few milliseconds to them.
 * It presents to a window of the X server DISPLAY names, or without one to a VK_EXT_headless_surface, which lavapipe has and
 * NVIDIA's driver does not present to. lavapipe runs the submissions on the processor, one after the other: a pass there says that
 * the layer paces and nothing hangs, and not that the fault is absent.
 * Build: cc -O2 -Wall -Wextra -Werror -o vk-anti-lag-runaway vk-anti-lag-runaway.c -lvulkan -lxcb
 * Usage: vk-anti-lag-runaway [DEVICE-NAME-PART]; ENABLE_LAYER_MESA_ANTI_LAG=1 gives the extension from Mesa's layer.
 * One line a device; exit 0 when every device passed, 1 on a failure, 77 when a device lacks what the test needs.
 * Created by Daniel Ramos (Capitain Jack) 2026/12/26. Copyright 2026 under the GNU GPL3 License. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <xcb/xcb.h>
#include <vulkan/vulkan.h>
#include <vulkan/vulkan_xcb.h>

#define FRAMES 240
#define MEASURED 120
#define LIMITED 20 /* the first frames run at 25 a second: the GPU is idle in between, which is what starts the runaway */
#define LIMIT 2.5
#define RUNAWAY 0.050
#define CPU_SIZE (16u << 20)
#define GPU_SIZE (256u << 20)
#define GPU_COPIES 4 /* several milliseconds: more than the millisecond of slack the layer leaves */
#define IMAGES 8
#define CHECK(call) do { VkResult r = (call); if (r < 0) { printf("FAIL %s: %s returned %d\n", name, #call, r); return 1; } } while (0)

static double now(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec + t.tv_nsec / 1e9;
}

static int has(const VkExtensionProperties *ext, uint32_t n, const char *want)
{
    for (uint32_t i = 0; i < n; i++)
        if (!strcmp(ext[i].extensionName, want))
            return 1;
    return 0;
}

struct loop {
    VkDevice device;
    VkQueue queue[2];
    VkSwapchainKHR swapchain;
    VkCommandBuffer copy[2], ready[IMAGES];
    VkSemaphore done[IMAGES];
    VkFence acquired, frame[2], early[2];
    PFN_vkAntiLagUpdateAMD update;
};

/* the seconds the last MEASURED frames took */
static int frames(const char *name, struct loop *l, int anti_lag, double *seconds, double *slept)
{
    double start = 0;
    *slept = 0;
    for (int f = 0; f < FRAMES; f++) {
        if (f == FRAMES - MEASURED)
            start = now();
        uint32_t image;
        CHECK(vkAcquireNextImageKHR(l->device, l->swapchain, 1000000000ull, VK_NULL_HANDLE, l->acquired, &image));
        CHECK(vkWaitForFences(l->device, 1, &l->acquired, VK_TRUE, 1000000000ull));
        CHECK(vkResetFences(l->device, 1, &l->acquired));
        CHECK(vkWaitForFences(l->device, 1, &l->early[f & 1], VK_TRUE, 2000000000ull));
        CHECK(vkResetFences(l->device, 1, &l->early[f & 1]));
        VkSubmitInfo early = {.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &l->copy[0]};
        CHECK(vkQueueSubmit(l->queue[1], 1, &early, l->early[f & 1]));
        if (anti_lag) {
            VkAntiLagDataAMD on = {.sType = VK_STRUCTURE_TYPE_ANTI_LAG_DATA_AMD, .mode = VK_ANTI_LAG_MODE_ON_AMD,
                                   .maxFPS = f < LIMITED ? 25 : 0};
            double before = now();
            l->update(l->device, &on);
            if (f >= FRAMES - MEASURED)
                *slept += now() - before;
        }
        /* two frames in flight, as a program with a render thread has */
        CHECK(vkWaitForFences(l->device, 1, &l->frame[f & 1], VK_TRUE, 2000000000ull));
        CHECK(vkResetFences(l->device, 1, &l->frame[f & 1]));
        VkCommandBuffer both[2] = {l->copy[1], l->ready[image]};
        VkSubmitInfo late = {.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 2, .pCommandBuffers = both,
                             .signalSemaphoreCount = 1, .pSignalSemaphores = &l->done[image]};
        CHECK(vkQueueSubmit(l->queue[0], 1, &late, l->frame[f & 1]));
        VkPresentInfoKHR present = {.sType = VK_STRUCTURE_TYPE_PRESENT_INFO_KHR, .waitSemaphoreCount = 1,
                                    .pWaitSemaphores = &l->done[image], .swapchainCount = 1, .pSwapchains = &l->swapchain,
                                    .pImageIndices = &image};
        /* both queues present, so the layer times both */
        CHECK(vkQueuePresentKHR(l->queue[f & 1], &present));
    }
    *seconds = now() - start;
    if (anti_lag) {
        VkAntiLagDataAMD off = {.sType = VK_STRUCTURE_TYPE_ANTI_LAG_DATA_AMD, .mode = VK_ANTI_LAG_MODE_OFF_AMD};
        l->update(l->device, &off);
    }
    CHECK(vkDeviceWaitIdle(l->device));
    return 0;
}

static int run(VkInstance instance, VkPhysicalDevice gpu, const char *part, xcb_connection_t *x, xcb_window_t window)
{
    VkPhysicalDeviceProperties props;
    vkGetPhysicalDeviceProperties(gpu, &props);
    const char *name = props.deviceName;
    if (part && !strstr(name, part))
        return -1;

    static VkExtensionProperties ext[1024];
    uint32_t n = 1024;
    CHECK(vkEnumerateDeviceExtensionProperties(gpu, NULL, &n, ext));
    if (!has(ext, n, VK_AMD_ANTI_LAG_EXTENSION_NAME) || !has(ext, n, VK_KHR_SWAPCHAIN_EXTENSION_NAME)) {
        printf("ABSENT %s: no VK_AMD_anti_lag or no VK_KHR_swapchain\n", name);
        return 77;
    }
    VkSurfaceKHR surface;
    if (x) {
        VkXcbSurfaceCreateInfoKHR info = {.sType = VK_STRUCTURE_TYPE_XCB_SURFACE_CREATE_INFO_KHR, .connection = x,
                                          .window = window};
        CHECK(vkCreateXcbSurfaceKHR(instance, &info, NULL, &surface));
    } else {
        VkHeadlessSurfaceCreateInfoEXT info = {.sType = VK_STRUCTURE_TYPE_HEADLESS_SURFACE_CREATE_INFO_EXT};
        PFN_vkCreateHeadlessSurfaceEXT create =
            (PFN_vkCreateHeadlessSurfaceEXT)vkGetInstanceProcAddr(instance, "vkCreateHeadlessSurfaceEXT");
        CHECK(create(instance, &info, NULL, &surface));
    }

    VkQueueFamilyProperties families[32];
    uint32_t count = 32, family = 0;
    vkGetPhysicalDeviceQueueFamilyProperties(gpu, &count, families);
    VkBool32 presents = VK_FALSE;
    for (; family < count; family++) {
        if (!(families[family].queueFlags & VK_QUEUE_GRAPHICS_BIT))
            continue;
        CHECK(vkGetPhysicalDeviceSurfaceSupportKHR(gpu, family, surface, &presents));
        if (presents)
            break;
    }
    if (!presents) {
        printf("ABSENT %s: no graphics queue presents to the surface\n", name);
        return 77;
    }

    /* The first submission of a frame goes to a second queue that runs beside the first one: a compute queue that presents.
     * A device without one gets both submissions on one queue. */
    uint32_t beside = family;
    for (uint32_t i = 0; i < count; i++) {
        VkBool32 can = VK_FALSE;
        CHECK(vkGetPhysicalDeviceSurfaceSupportKHR(gpu, i, surface, &can));
        if (can && families[i].timestampValidBits && (families[i].queueFlags & VK_QUEUE_COMPUTE_BIT) &&
            !(families[i].queueFlags & VK_QUEUE_GRAPHICS_BIT)) {
            beside = i;
            break;
        }
    }

    const float priority = 1.0f;
    const char *enabled[] = {VK_AMD_ANTI_LAG_EXTENSION_NAME, VK_KHR_SWAPCHAIN_EXTENSION_NAME};
    VkPhysicalDeviceAntiLagFeaturesAMD lag = {VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_ANTI_LAG_FEATURES_AMD, NULL, VK_TRUE};
    VkDeviceQueueCreateInfo queue_info[2];
    for (int i = 0; i < 2; i++)
        queue_info[i] = (VkDeviceQueueCreateInfo){.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueCount = 1,
                                                  .queueFamilyIndex = i ? beside : family, .pQueuePriorities = &priority};
    VkDeviceCreateInfo device_info = {.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .pNext = &lag,
                                      .queueCreateInfoCount = beside == family ? 1 : 2, .pQueueCreateInfos = queue_info, .enabledExtensionCount = 2,
                                      .ppEnabledExtensionNames = enabled};
    struct loop l = {0};
    CHECK(vkCreateDevice(gpu, &device_info, NULL, &l.device));
    l.update = (PFN_vkAntiLagUpdateAMD)vkGetDeviceProcAddr(l.device, "vkAntiLagUpdateAMD");
    if (!l.update) {
        printf("FAIL %s: vkAntiLagUpdateAMD has no address\n", name);
        return 1;
    }
    vkGetDeviceQueue(l.device, family, 0, &l.queue[0]);
    vkGetDeviceQueue(l.device, beside, 0, &l.queue[1]);

    VkSurfaceCapabilitiesKHR caps;
    CHECK(vkGetPhysicalDeviceSurfaceCapabilitiesKHR(gpu, surface, &caps));
    VkSurfaceFormatKHR format;
    uint32_t one = 1;
    CHECK(vkGetPhysicalDeviceSurfaceFormatsKHR(gpu, surface, &one, &format));
    uint32_t images = caps.minImageCount < 3 ? 3 : caps.minImageCount;
    /* a present mode that does not wait for the screen, so that only the GPU and the sleep make a frame long */
    VkPresentModeKHR modes[16], mode = VK_PRESENT_MODE_FIFO_KHR;
    uint32_t mode_count = 16;
    CHECK(vkGetPhysicalDeviceSurfacePresentModesKHR(gpu, surface, &mode_count, modes));
    for (uint32_t i = 0; i < mode_count; i++)
        if (modes[i] == VK_PRESENT_MODE_IMMEDIATE_KHR ||
            (modes[i] == VK_PRESENT_MODE_MAILBOX_KHR && mode == VK_PRESENT_MODE_FIFO_KHR))
            mode = modes[i];
    const uint32_t both[2] = {family, beside};
    VkSwapchainCreateInfoKHR chain = {
        .sType = VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR, .surface = surface, .minImageCount = images,
        .imageFormat = format.format, .imageColorSpace = format.colorSpace, .imageExtent = {256, 256}, .imageArrayLayers = 1,
        .imageUsage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, .preTransform = caps.currentTransform,
        .compositeAlpha = VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR, .presentMode = mode,
        .imageSharingMode = beside == family ? VK_SHARING_MODE_EXCLUSIVE : VK_SHARING_MODE_CONCURRENT,
        .queueFamilyIndexCount = beside == family ? 0 : 2, .pQueueFamilyIndices = both, .clipped = VK_TRUE};
    CHECK(vkCreateSwapchainKHR(l.device, &chain, NULL, &l.swapchain));
    VkImage image[IMAGES];
    CHECK(vkGetSwapchainImagesKHR(l.device, l.swapchain, &images, NULL));
    if (images > IMAGES) {
        printf("FAIL %s: %u swapchain images, the test holds %d\n", name, images, IMAGES);
        return 1;
    }
    CHECK(vkGetSwapchainImagesKHR(l.device, l.swapchain, &images, image));

    /* one source and one destination per submission, in the device's own memory */
    VkPhysicalDeviceMemoryProperties types;
    vkGetPhysicalDeviceMemoryProperties(gpu, &types);
    VkDeviceSize size = props.deviceType == VK_PHYSICAL_DEVICE_TYPE_CPU ? CPU_SIZE : GPU_SIZE;
    VkBuffer buffer[3];
    for (int i = 0; i < 3; i++) {
        VkBufferCreateInfo info = {.sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = size,
                                   .sharingMode = beside == family ? VK_SHARING_MODE_EXCLUSIVE : VK_SHARING_MODE_CONCURRENT,
                                   .queueFamilyIndexCount = beside == family ? 0 : 2, .pQueueFamilyIndices = both,
                                   .usage = VK_BUFFER_USAGE_TRANSFER_SRC_BIT | VK_BUFFER_USAGE_TRANSFER_DST_BIT};
        CHECK(vkCreateBuffer(l.device, &info, NULL, &buffer[i]));
        VkMemoryRequirements need;
        vkGetBufferMemoryRequirements(l.device, buffer[i], &need);
        uint32_t type = 0;
        while (type < types.memoryTypeCount && !((need.memoryTypeBits >> type & 1) &&
               (types.memoryTypes[type].propertyFlags & VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT)))
            type++;
        VkMemoryAllocateInfo memory_info = {.sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = need.size,
                                            .memoryTypeIndex = type};
        VkDeviceMemory memory;
        CHECK(vkAllocateMemory(l.device, &memory_info, NULL, &memory));
        CHECK(vkBindBufferMemory(l.device, buffer[i], memory, 0));
    }

    VkCommandPoolCreateInfo pool_info = {.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = family};
    VkCommandPool pool, beside_pool;
    CHECK(vkCreateCommandPool(l.device, &pool_info, NULL, &pool));
    pool_info.queueFamilyIndex = beside;
    CHECK(vkCreateCommandPool(l.device, &pool_info, NULL, &beside_pool));
    VkCommandBufferAllocateInfo alloc = {.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = pool,
                                         .level = VK_COMMAND_BUFFER_LEVEL_PRIMARY, .commandBufferCount = 1};
    VkCommandBufferBeginInfo begin = {.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
                                      .flags = VK_COMMAND_BUFFER_USAGE_SIMULTANEOUS_USE_BIT};
    /* The barrier stands before each copy, not after it: the time a submission starts is then taken while the copy before it
     * still runs, as in a program whose submissions do not wait for each other. */
    VkMemoryBarrier barrier = {.sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER, .srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT,
                               .dstAccessMask = VK_ACCESS_TRANSFER_READ_BIT | VK_ACCESS_TRANSFER_WRITE_BIT};
    VkBufferCopy region = {0, 0, size};
    for (int i = 0; i < 2; i++) {
        alloc.commandPool = i ? pool : beside_pool;
        CHECK(vkAllocateCommandBuffers(l.device, &alloc, &l.copy[i]));
        CHECK(vkBeginCommandBuffer(l.copy[i], &begin));
        for (int n = 0; n < (props.deviceType == VK_PHYSICAL_DEVICE_TYPE_CPU ? 1 : GPU_COPIES); n++) {
            vkCmdPipelineBarrier(l.copy[i], VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 1, &barrier, 0,
                                 NULL, 0, NULL);
            vkCmdCopyBuffer(l.copy[i], buffer[0], buffer[1 + i], 1, &region);
        }
        CHECK(vkEndCommandBuffer(l.copy[i]));
    }
    VkSemaphoreCreateInfo semaphore = {.sType = VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO};
    for (uint32_t i = 0; i < images; i++) {
        CHECK(vkCreateSemaphore(l.device, &semaphore, NULL, &l.done[i]));
        CHECK(vkAllocateCommandBuffers(l.device, &alloc, &l.ready[i]));
        CHECK(vkBeginCommandBuffer(l.ready[i], &begin));
        VkImageMemoryBarrier to = {.sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER, .newLayout = VK_IMAGE_LAYOUT_PRESENT_SRC_KHR,
                                   .srcQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED, .dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED,
                                   .image = image[i], .subresourceRange = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1}};
        vkCmdPipelineBarrier(l.ready[i], VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, 0, 0, NULL,
                             0, NULL, 1, &to);
        CHECK(vkEndCommandBuffer(l.ready[i]));
    }
    VkFenceCreateInfo fence = {.sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO};
    CHECK(vkCreateFence(l.device, &fence, NULL, &l.acquired));
    fence.flags = VK_FENCE_CREATE_SIGNALED_BIT;
    CHECK(vkCreateFence(l.device, &fence, NULL, &l.frame[0]));
    CHECK(vkCreateFence(l.device, &fence, NULL, &l.frame[1]));
    CHECK(vkCreateFence(l.device, &fence, NULL, &l.early[0]));
    CHECK(vkCreateFence(l.device, &fence, NULL, &l.early[1]));

    double without, with, slept;
    if (frames(name, &l, 0, &without, &slept) || frames(name, &l, 1, &with, &slept))
        return 1;
    vkDestroyDevice(l.device, NULL);
    vkDestroySurfaceKHR(instance, surface, NULL);
    int ok = with <= LIMIT * without || with / MEASURED < RUNAWAY;
    printf("%s %s: a frame takes %.2f ms without anti-lag and %.2f ms with it, %.2f ms of that asleep (a runaway: %.1f times as long and at least %.0f ms)\n",
           ok ? "PASS" : "FAIL", name, 1e3 * without / MEASURED, 1e3 * with / MEASURED, 1e3 * slept / MEASURED, LIMIT, 1e3 * RUNAWAY);
    return !ok;
}

int main(int argc, char **argv)
{
    const char *name = "instance";
    xcb_connection_t *x = NULL;
    xcb_window_t window = 0;
    if (getenv("DISPLAY")) {
        x = xcb_connect(NULL, NULL);
        if (xcb_connection_has_error(x)) {
            printf("FAIL: no X server at DISPLAY=%s\n", getenv("DISPLAY"));
            return 1;
        }
        xcb_screen_t *screen = xcb_setup_roots_iterator(xcb_get_setup(x)).data;
        window = xcb_generate_id(x);
        xcb_create_window(x, XCB_COPY_FROM_PARENT, window, screen->root, 0, 0, 256, 256, 0, XCB_WINDOW_CLASS_INPUT_OUTPUT,
                          screen->root_visual, 0, NULL);
        xcb_map_window(x, window);
        xcb_flush(x);
    }
    const char *enabled[] = {VK_KHR_SURFACE_EXTENSION_NAME,
                             x ? VK_KHR_XCB_SURFACE_EXTENSION_NAME : VK_EXT_HEADLESS_SURFACE_EXTENSION_NAME};
    VkApplicationInfo app = {.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO, .apiVersion = VK_API_VERSION_1_3};
    VkInstanceCreateInfo info = {.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app,
                                 .enabledExtensionCount = 2, .ppEnabledExtensionNames = enabled};
    VkInstance instance;
    CHECK(vkCreateInstance(&info, NULL, &instance));
    VkPhysicalDevice gpus[16];
    uint32_t count = 16;
    CHECK(vkEnumeratePhysicalDevices(instance, &count, gpus));
    int ran = 0, failed = 0, absent = 0;
    for (uint32_t i = 0; i < count; i++) {
        int r = run(instance, gpus[i], argc > 1 ? argv[1] : NULL, x, window);
        ran += r >= 0;
        failed |= r == 1;
        absent |= r == 77;
    }
    if (!ran)
        printf("FAIL: no Vulkan device%s%s\n", argc > 1 ? " named " : "", argc > 1 ? argv[1] : "");
    return !ran || failed ? 1 : absent ? 77 : 0;
}
