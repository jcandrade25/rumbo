// What the menus of the Simulator app did until Xcode 27 took the app away: connects a car to a booted iPhone and
// touches its screen. It stays, because the car goes away with it.
//
//   car-session <udid> "$(xcode-select -p)" < touches
//
// A touch is a line with two numbers from 0 to 1, across and down. The steps are the ones that tddworks/baguette
// (Apache-2.0) found and wrote down.
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach/mach_time.h>
#import <malloc/malloc.h>
#import <objc/message.h>
#import <objc/runtime.h>

static id find(NSString *udid, NSString *developer) {
    if (!dlopen("/Library/Developer/PrivateFrameworks/CoreSimulator.framework/CoreSimulator", RTLD_NOW | RTLD_GLOBAL)) {
        NSLog(@"CoreSimulator: %s", dlerror());
        return nil;
    }
    NSError *error = nil;
    id context = ((id (*)(id, SEL, id, NSError **))objc_msgSend)(objc_getClass("SimServiceContext"),
        sel_registerName("sharedServiceContextForDeveloperDir:error:"), developer, &error);
    id set = ((id (*)(id, SEL, NSError **))objc_msgSend)(context, sel_registerName("defaultDeviceSetWithError:"), &error);
    for (id device in [set valueForKey:@"devices"]) {
        if ([[[device valueForKey:@"UDID"] UUIDString] isEqual:udid]) return device;
    }
    NSLog(@"no such iPhone: %@", error);
    return nil;
}

static void *kit;
static id client;

static BOOL openKit(id device, NSString *developer) {
    NSString *name = @"SimulatorKit.framework/SimulatorKit";
    for (NSString *folder in @[[developer stringByAppendingPathComponent:@"Library/PrivateFrameworks"],
                               [developer.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"SharedFrameworks"]]) {
        if (!kit) kit = dlopen([folder stringByAppendingPathComponent:name].UTF8String, RTLD_NOW);
    }
    if (!kit) { NSLog(@"SimulatorKit: %s", dlerror()); return NO; }
    Class owner = NSClassFromString(@"_TtC12SimulatorKit24SimDeviceLegacyHIDClient");
    NSError *error = nil;
    client = ((id (*)(id, SEL, id, NSError **))objc_msgSend)([owner alloc], sel_registerName("initWithDevice:error:"), device, &error);
    if (!client) NSLog(@"no way to touch: %@", error);
    return client != nil;
}

static BOOL sendMessage(void *message) {
    if (!message) return NO;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block BOOL arrived = NO;
    ((void (*)(id, SEL, void *, BOOL, dispatch_queue_t, void (^)(NSError *)))objc_msgSend)(client,
        sel_registerName("sendWithMessage:freeWhenDone:completionQueue:completion:"), message, YES,
        dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^(NSError *failed) {
            if (failed) NSLog(@"the touch: %@", failed);
            arrived = failed == nil;
            dispatch_semaphore_signal(done);
        });
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
    return arrived;
}

// The screen of the car has nothing to be touched with until it is asked for. A touch before that takes the iPhone down.
static BOOL makeTouchScreen(void) {
    for (NSString *name in @[@"IndigoHIDMessageToCreatePointerService", @"IndigoHIDMessageToCreateMouseService"]) {
        void *(*make)(void) = dlsym(kit, name.UTF8String);
        if (make) sendMessage(make());
        usleep(20000);
    }
    void *(*make)(uint8_t) = dlsym(kit, "IndigoHIDMessageToCreateCarPlayService");
    BOOL made = make && sendMessage(make(1));
    usleep(20000);
    return made;
}

typedef enum { lands, moves, lifts } Step;

static void finger(double x, double y, Step step) {
    typedef CFTypeRef (*Parent)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, double, double, double, double, double, bool, bool, uint32_t);
    typedef CFTypeRef (*Child)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, double, double, double, double, double, bool, bool, uint32_t);
    Parent parent = (Parent)dlsym(RTLD_DEFAULT, "IOHIDEventCreateDigitizerEvent");
    Child child = (Child)dlsym(RTLD_DEFAULT, "IOHIDEventCreateDigitizerFingerEvent");
    void (*append)(CFTypeRef, CFTypeRef, uint32_t) = dlsym(RTLD_DEFAULT, "IOHIDEventAppendEvent");
    void *(*wrap)(CFTypeRef) = dlsym(kit, "IndigoHIDMessageForTrackpadEventFromHIDEventRef");
    if (!parent || !child || !append || !wrap) { NSLog(@"this Xcode has no touches: %d %d %d %d", !!parent, !!child, !!append, !!wrap); return; }
    uint64_t now = mach_absolute_time();
    BOOL down = step != lifts;
    uint32_t mask = step == lands ? 7 : step == moves ? 4 : 6; // range, touch and position; a move is only position
    CFTypeRef hand = parent(NULL, now, 2, 0, 1, mask, 0, x, y, 0, 0, 0, down, down, 0);
    CFTypeRef tip = child(NULL, now, 1, 1, mask, x, y, 0, 0, 0, down, down, 0);
    append(hand, tip, 0);
    char *message = wrap(hand);
    if (message) {
        BOOL top = y <= 0.15; // the buttons of a map are there
        for (size_t at = 0; at <= 0xa0 && at + 0x70 <= malloc_size(message); at += 0xa0) {
            *(uint32_t *)(message + at + 0x6c) = 1; // the car; any other number takes the iPhone down
            message[at + 0x3a] = top ? 4 : 0;
            message[at + 0x3b] = top ? 8 : 0;
        }
        sendMessage(message);
    } else NSLog(@"the touch was not made");
    CFRelease(tip);
    CFRelease(hand);
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (argc < 3) return 2;
        id device = find(@(argv[1]), @(argv[2]));
        if (!device) return 3;
        BOOL touches = openKit(device, @(argv[2])) && makeTouchScreen();
        SEL enable = sel_registerName("enableCarPlay:error:");
        if (![device respondsToSelector:enable]) { NSLog(@"this Xcode cannot connect a car"); return 4; }
        NSError *error = nil;
        BOOL started = ((BOOL (*)(id, SEL, BOOL, NSError **))objc_msgSend)(device, enable, YES, &error);
        NSLog(@"the car: %@ %@, %@ touches", started ? @"connected" : @"refused", error ?: @"", touches ? @"with" : @"without");
        if (!started) return 1;
        char line[200];
        while (fgets(line, sizeof line, stdin)) {
            double x, y, toX, toY, seconds;
            int read = touches ? sscanf(line, "%lf %lf %lf %lf %lf", &x, &y, &toX, &toY, &seconds) : 0;
            if (read != 2 && read != 5) continue;
            finger(x, y, lands);
            if (read == 2) usleep(60000);
            else for (int at = 1, of = MAX(seconds * 60, 1); at <= of; at++) {
                usleep(16000);
                finger(x + (toX - x) * at / of, y + (toY - y) * at / of, moves);
            }
            finger(read == 5 ? toX : x, read == 5 ? toY : y, lifts);
            NSLog(@"touched %s", line);
        }
        sleep(3400);
    }
    return 0;
}
