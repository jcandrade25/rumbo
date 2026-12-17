// Makes the Simulator's CarPlay behave like the one in a car. scripts/simulator/car.sh builds it and loads it into
// CarPlay. It is never part of the app.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <string.h>

// 1. A simulated iPhone never learns which countries have Apple's maps for cars. Here every country has them, and the
//    welcome screen is over.
static BOOL yes(id self, SEL _cmd) { return YES; }

static void answerYes(Class owner, const char *question) {
    unsigned count = 0;
    Method *methods = class_copyMethodList(owner, &count);
    for (unsigned i = 0; i < count; i++) {
        if (strcmp(sel_getName(method_getName(methods[i])), question) == 0) method_setImplementation(methods[i], (IMP)yes);
    }
    free(methods);
}

// 2. The Simulator lacks two methods that CarPlay asks its car and its apps for. Without the second one, what draws the
//    cards of a navigation app falls as soon as its map comes up, on iOS 26.5 too: the library has to be there by then.
static NSInteger none(id self, SEL _cmd) { return 0; }
static BOOL no(id self, SEL _cmd) { return NO; }

static void addMissing(const char *framework, const char *owner, const char *name, IMP with, const char *types) {
    dlopen(framework, RTLD_NOW);
    Class found = objc_getClass(owner);
    SEL selector = sel_registerName(name);
    if (found && !class_getInstanceMethod(found, selector)) class_addMethod(found, selector, with, types);
}

// 3. What draws Apple's cards does not know here that its screen is the one of a car, so UIKit gives it the top bar of an
//    iPhone, which comes out empty: not even Apple's Configuración has its title. This gives it the bar of the cars.
static Class (*barOfPhone)(id, SEL, id);
static Class barOfCar(id self, SEL _cmd, id bar) {
    return objc_getClass("_UINavigationBarVisualProviderCarPlaySolarium") ?: barOfPhone(self, _cmd, bar);
}

static void useBarOfCar(void) {
    Method choice = class_getClassMethod(objc_getClass("UINavigationBar"), sel_registerName("_visualProviderClassForNavigationBar:"));
    if (choice) barOfPhone = (Class (*)(id, SEL, id))method_setImplementation(choice, (IMP)barOfCar);
}

// 4. Says where things are, to touch them: a line "0.458 0.633 Rumbo" for each one on the screen now, written again every
//    second. The icons go to /tmp/car-icons.txt and the words of Apple's cards to /tmp/car-words.txt. No class of UIKit
//    is named in the code, because this library is loaded into programs that have no UIKit.
typedef void (^Say)(CGRect box, NSString *words);

static void eachView(UIView *one, void (^visit)(UIView *)) {
    visit(one);
    for (UIView *child in one.subviews) eachView(child, visit);
}

static NSArray<UIWindow *> *windows(void) {
    return ((id (*)(id, SEL, BOOL, BOOL))objc_msgSend)(objc_getClass("UIWindow"), sel_registerName("allWindowsIncludingInternalWindows:onlyVisibleWindows:"), YES, YES);
}

static void keepSaying(NSString *file, void (*look)(UIWindow *, Say)) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        NSMutableString *out = [NSMutableString string];
        for (UIWindow *window in windows()) {
            CGSize size = window.bounds.size;
            if (size.width < 1 || size.height < 1) continue;
            look(window, ^(CGRect box, NSString *words) {
                double across = (box.origin.x + box.size.width / 2) / size.width, down = (box.origin.y + box.size.height / 2) / size.height;
                if (across > 0 && across < 1 && down > 0 && down < 1) [out appendFormat:@"%.3f %.3f %@\n", across, down, words];
            });
        }
        [out writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
        keepSaying(file, look);
    });
}

static void icons(UIWindow *window, Say say) {
    eachView(window, ^(UIView *one) {
        if (![one respondsToSelector:sel_registerName("icon")]) return;
        id icon = ((id (*)(id, SEL))objc_msgSend)(one, sel_registerName("icon"));
        if (![icon respondsToSelector:sel_registerName("displayName")]) return;
        CGRect box = [one convertRect:one.bounds toView:nil];
        if (box.size.width >= 30) say(box, ((id (*)(id, SEL))objc_msgSend)(icon, sel_registerName("displayName")));
    });
}

// The rows of a list do not say their words, so they are "row 1", "row 2"...
static void words(UIWindow *window, Say say) {
    NSMutableArray<NSNumber *> *rows = [NSMutableArray array];
    eachView(window, ^(UIView *one) {
        for (UIView *up = one; up; up = up.superview) if (up.hidden || up.alpha < 0.02) return;
        CGRect box = [one convertRect:one.bounds toView:nil];
        if (box.size.width < 4 || box.size.height < 4) return;
        BOOL row = [one isKindOfClass:objc_getClass("UITableViewCell")] || [one isKindOfClass:objc_getClass("UICollectionViewCell")]; // iOS 26, iOS 27
        if (row) [rows addObject:@(box.origin.y + box.size.height / 2)];
        NSString *text = [one respondsToSelector:@selector(text)] ? [(UILabel *)one text] : nil;
        if (text.length) say(box, text);
    });
    [rows sortUsingSelector:@selector(compare:)];
    [rows enumerateObjectsUsingBlock:^(NSNumber *middle, NSUInteger at, BOOL *stop) {
        say(CGRectMake(0, middle.doubleValue, window.bounds.size.width, 0), [NSString stringWithFormat:@"row %lu", (unsigned long)at + 1]);
    }];
}

__attribute__((constructor)) static void start(void) {
    if (strcmp(getprogname(), "CarPlayTemplateUIHost") == 0) {
        useBarOfCar();
        keepSaying(@"/tmp/car-words.txt", words);
        return addMissing("/System/Library/PrivateFrameworks/CarPlaySupport.framework/CarPlaySupport", "CPSTemplateInstance",
                          "vehicleSupportsDestinationSharing", (IMP)no, "B16@0:8");
    }
    if (strcmp(getprogname(), "CarPlay") != 0) return;
    addMissing("/System/Library/PrivateFrameworks/CarKit.framework/CarKit", "CARSession", "appearancePreference", (IMP)none, "q16@0:8");
    dlopen("/System/Library/PrivateFrameworks/GeoServices.framework/GeoServices", RTLD_NOW);
    dlopen("/System/Library/PrivateFrameworks/DashBoard.framework/DashBoard", RTLD_NOW);
    unsigned count = 0;
    Class *classes = objc_copyClassList(&count);
    for (unsigned i = 0; i < count; i++) {
        answerYes(classes[i], "isGeoSupported");
        answerYes(object_getClass(classes[i]), "isGeoSupported");
        answerYes(classes[i], "currentCountrySupportsCarIntegration");
        answerYes(classes[i], "finishedWelcome");
    }
    free(classes);
    keepSaying(@"/tmp/car-icons.txt", icons);
}
