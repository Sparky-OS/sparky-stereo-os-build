/* Calls vkAntiLagUpdateAMD on every device that has VK_AMD_anti_lag, whoever provides it: a driver, or Mesa's anti-lag
 * layer (ENABLE_LAYER_MESA_ANTI_LAG=1). Each frame of 24 marks its input stage with maxFPS 50, submits one recorded
 * command buffer and marks its present stage, so the pacing is measurable: the 23 waits must take 0.44 s to 2 s.
 * Build: cc -O2 -Wall -Wextra -Werror -o vk-anti-lag vk-anti-lag.c -lvulkan
 * One line a device; exit 0 when every device passed, 1 on a failure, 77 when a device lacks the extension.
 * Created by Daniel Ramos (Capitain Jack) 2026/12/24. Copyright 2026 under the GNU GPL3 License. */
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <vulkan/vulkan.h>

#define FRAMES 24
#define CHECK(call) do { VkResult r = (call); if (r != VK_SUCCESS) { printf("FAIL %s: %s returned %d\n", name, #call, r); return 1; } } while (0)

static double now(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec + t.tv_nsec / 1e9;
}

static int run(VkPhysicalDevice gpu)
{
    VkPhysicalDeviceProperties props;
    vkGetPhysicalDeviceProperties(gpu, &props);
    const char *name = props.deviceName;

    static VkExtensionProperties ext[1024];
    uint32_t n = 1024;
    CHECK(vkEnumerateDeviceExtensionProperties(gpu, NULL, &n, ext));
    int found = 0;
    for (uint32_t i = 0; i < n; i++)
        found |= !strcmp(ext[i].extensionName, VK_AMD_ANTI_LAG_EXTENSION_NAME);
    if (!found) {
        printf("ABSENT %s: no VK_AMD_anti_lag\n", name);
        return 77;
    }

    VkPhysicalDeviceAntiLagFeaturesAMD lag = {VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_ANTI_LAG_FEATURES_AMD, NULL, VK_FALSE};
    VkPhysicalDeviceFeatures2 features = {.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &lag};
    vkGetPhysicalDeviceFeatures2(gpu, &features);
    if (!lag.antiLag) {
        printf("FAIL %s: the extension is listed and its feature is off\n", name);
        return 1;
    }

    VkQueueFamilyProperties families[32];
    uint32_t count = 32, family = 0;
    vkGetPhysicalDeviceQueueFamilyProperties(gpu, &count, families);
    while (family < count && !(families[family].queueFlags & VK_QUEUE_GRAPHICS_BIT))
        family++;
    if (family == count) {
        printf("FAIL %s: no graphics queue\n", name);
        return 1;
    }

    const float priority = 1.0f;
    const char *enabled = VK_AMD_ANTI_LAG_EXTENSION_NAME;
    VkDeviceQueueCreateInfo queue_info = {.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = family,
                                          .queueCount = 1, .pQueuePriorities = &priority};
    VkDeviceCreateInfo device_info = {.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .pNext = &lag, .queueCreateInfoCount = 1,
                                      .pQueueCreateInfos = &queue_info, .enabledExtensionCount = 1,
                                      .ppEnabledExtensionNames = &enabled};
    VkDevice device;
    CHECK(vkCreateDevice(gpu, &device_info, NULL, &device));
    PFN_vkAntiLagUpdateAMD update = (PFN_vkAntiLagUpdateAMD)vkGetDeviceProcAddr(device, "vkAntiLagUpdateAMD");
    if (!update) {
        printf("FAIL %s: vkAntiLagUpdateAMD has no address\n", name);
        return 1;
    }
    VkQueue queue;
    vkGetDeviceQueue(device, family, 0, &queue);

    VkCommandPoolCreateInfo pool_info = {.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = family};
    VkCommandPool pool;
    CHECK(vkCreateCommandPool(device, &pool_info, NULL, &pool));
    VkCommandBufferAllocateInfo alloc = {.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = pool,
                                         .level = VK_COMMAND_BUFFER_LEVEL_PRIMARY, .commandBufferCount = 1};
    VkCommandBuffer cmd;
    CHECK(vkAllocateCommandBuffers(device, &alloc, &cmd));
    VkCommandBufferBeginInfo begin = {.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
                                      .flags = VK_COMMAND_BUFFER_USAGE_SIMULTANEOUS_USE_BIT};
    CHECK(vkBeginCommandBuffer(cmd, &begin));
    CHECK(vkEndCommandBuffer(cmd));
    VkSubmitInfo submit = {.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &cmd};

    double start = 0;
    for (uint64_t frame = 1; frame <= FRAMES; frame++) {
        VkAntiLagPresentationInfoAMD stage = {.sType = VK_STRUCTURE_TYPE_ANTI_LAG_PRESENTATION_INFO_AMD,
                                              .stage = VK_ANTI_LAG_STAGE_INPUT_AMD, .frameIndex = frame};
        VkAntiLagDataAMD data = {.sType = VK_STRUCTURE_TYPE_ANTI_LAG_DATA_AMD, .mode = VK_ANTI_LAG_MODE_ON_AMD, .maxFPS = 50,
                                 .pPresentationInfo = &stage};
        update(device, &data);
        if (frame == 1)
            start = now();
        CHECK(vkQueueSubmit(queue, 1, &submit, VK_NULL_HANDLE));
        stage.stage = VK_ANTI_LAG_STAGE_PRESENT_AMD;
        update(device, &data);
    }
    double took = now() - start;
    VkAntiLagDataAMD off = {.sType = VK_STRUCTURE_TYPE_ANTI_LAG_DATA_AMD, .mode = VK_ANTI_LAG_MODE_OFF_AMD};
    update(device, &off);
    CHECK(vkDeviceWaitIdle(device));
    vkDestroyCommandPool(device, pool, NULL);
    vkDestroyDevice(device, NULL);
    int ok = took >= 0.44 && took <= 2.0;
    printf("%s %s: %d frames at maxFPS 50 took %.3f s\n", ok ? "PASS" : "FAIL", name, FRAMES, took);
    return !ok;
}

int main(void)
{
    const char *name = "instance";
    VkApplicationInfo app = {.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO, .apiVersion = VK_API_VERSION_1_3};
    VkInstanceCreateInfo info = {.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app};
    VkInstance instance;
    CHECK(vkCreateInstance(&info, NULL, &instance));
    VkPhysicalDevice gpus[16];
    uint32_t count = 16;
    CHECK(vkEnumeratePhysicalDevices(instance, &count, gpus));
    int failed = 0, absent = 0;
    for (uint32_t i = 0; i < count; i++) {
        int r = run(gpus[i]);
        failed |= r == 1;
        absent |= r == 77;
    }
    vkDestroyInstance(instance, NULL);
    return !count || failed ? 1 : absent ? 77 : 0;
}
