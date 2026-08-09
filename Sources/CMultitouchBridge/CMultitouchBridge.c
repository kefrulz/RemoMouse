#include "CMultitouchBridge.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>

typedef const void *MTDeviceRef;

typedef struct { float x; float y; } RMPoint;
typedef struct { RMPoint position; RMPoint velocity; } RMVector;
typedef struct {
    int32_t frame;
    double timestamp;
    int32_t pathIndex;
    uint32_t state;
    int32_t fingerID;
    int32_t handID;
    RMVector normalizedVector;
    float pressure;
    int32_t reserved1;
    float angle;
    float majorAxis;
    float minorAxis;
    RMVector absoluteVector;
    int32_t reserved2;
    int32_t reserved3;
    float density;
} RMTouch;

typedef CFArrayRef (*CreateDeviceListFunction)(void);
typedef io_service_t (*GetDeviceServiceFunction)(MTDeviceRef);
typedef void (*FrameFunction)(MTDeviceRef, RMTouch *, size_t, double, size_t, void *);
typedef void (*RegisterFunction)(MTDeviceRef, FrameFunction, void *);
typedef int32_t (*StartFunction)(MTDeviceRef, int32_t);

static RMTouchCallback outputCallback = NULL;
static void *outputContext = NULL;
static CFMutableArrayRef retainedDevices = NULL;

static bool numberPropertyEquals(io_service_t service, CFStringRef key, int expected) {
    CFTypeRef property = IORegistryEntrySearchCFProperty(
        service, kIOServicePlane, key, kCFAllocatorDefault,
        kIORegistryIterateRecursively | kIORegistryIterateParents
    );
    if (!property || CFGetTypeID(property) != CFNumberGetTypeID()) {
        if (property) CFRelease(property);
        return false;
    }
    int value = 0;
    CFNumberGetValue((CFNumberRef)property, kCFNumberIntType, &value);
    CFRelease(property);
    return value == expected;
}

static void receiveFrame(MTDeviceRef device, RMTouch *touches, size_t count,
                         double timestamp, size_t frame, void *context) {
    (void)device; (void)timestamp; (void)frame; (void)context;
    if (!outputCallback) return;
    if (count == 0 || !touches) {
        outputCallback(0, 0, 0, 0, 0, outputContext);
        return;
    }
    RMTouch touch = touches[0];
    outputCallback(touch.normalizedVector.position.x,
                   touch.normalizedVector.position.y,
                   touch.pressure, touch.state, count, outputContext);
}

bool RMStartRemoteTouch(RMTouchCallback callback, void *context) {
    outputCallback = callback;
    outputContext = context;

    void *framework = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport",
        RTLD_NOW | RTLD_LOCAL
    );
    if (!framework) return false;

    CreateDeviceListFunction createList = (CreateDeviceListFunction)dlsym(framework, "MTDeviceCreateList");
    GetDeviceServiceFunction getService = (GetDeviceServiceFunction)dlsym(framework, "MTDeviceGetService");
    RegisterFunction registerFrame = (RegisterFunction)dlsym(framework, "MTRegisterContactFrameCallbackWithRefcon");
    StartFunction startDevice = (StartFunction)dlsym(framework, "MTDeviceStart");
    if (!createList || !getService || !registerFrame || !startDevice) return false;

    CFArrayRef devices = createList();
    if (!devices) return false;
    CFMutableArrayRef startedDevices = CFArrayCreateMutable(
        kCFAllocatorDefault,
        0,
        &kCFTypeArrayCallBacks
    );

    bool started = false;
    CFIndex count = CFArrayGetCount(devices);
    for (CFIndex index = 0; index < count; index++) {
        MTDeviceRef device = CFArrayGetValueAtIndex(devices, index);
        io_service_t service = getService(device);
        if (!service) continue;
        bool vendorMatches = numberPropertyEquals(service, CFSTR("VendorID"), 76);
        bool productMatches = numberPropertyEquals(service, CFSTR("ProductID"), 621);
        if (!vendorMatches || !productMatches) continue;

        registerFrame(device, receiveFrame, context);
        int32_t status = startDevice(device, 0);
        if (status == 0) {
            CFArrayAppendValue(startedDevices, device);
            started = true;
        }
    }
    CFRelease(devices);
    if (started) {
        if (retainedDevices) CFRelease(retainedDevices);
        retainedDevices = startedDevices;
    } else {
        CFRelease(startedDevices);
    }
    return started;
}
