// Makes the Simulator's CarPlay behave like the one in a car. scripts/simulator/car.sh builds it and loads it into
// CarPlay. It is never part of the app. Look for "car-library" in carplay.log.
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

// 3. Says where the icons are, to touch them: "icon Rumbo at 0.431 0.275". No class of UIKit is named in the code,
//    because this library is loaded into programs that have no UIKit.
static void eachView(UIView *one, void (^visit)(UIView *)) {
    visit(one);
    for (UIView *child in one.subviews) eachView(child, visit);
}

static NSArray<UIWindow *> *windows(void) {
    return ((id (*)(id, SEL, BOOL, BOOL))objc_msgSend)(objc_getClass("UIWindow"), sel_registerName("allWindowsIncludingInternalWindows:onlyVisibleWindows:"), YES, YES);
}

static void sayIcons(int times) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        for (UIWindow *window in windows()) {
            CGSize size = window.bounds.size;
            eachView(window, ^(UIView *one) {
                if (![one respondsToSelector:sel_registerName("icon")]) return;
                id icon = ((id (*)(id, SEL))objc_msgSend)(one, sel_registerName("icon"));
                if (![icon respondsToSelector:sel_registerName("displayName")]) return;
                CGRect box = [one convertRect:one.bounds toView:nil];
                if (box.size.width < 30 || size.width < 1 || size.height < 1) return;
                NSLog(@"car-library: icon %@ at %.3f %.3f", ((id (*)(id, SEL))objc_msgSend)(icon, sel_registerName("displayName")),
                      (box.origin.x + box.size.width / 2) / size.width, (box.origin.y + box.size.height / 2) / size.height);
            });
        }
        if (times > 1) sayIcons(times - 1);
    });
}

// 4. And where the words of the cards are, also to touch them: a line "0.281 0.763 Ir" for each in /tmp/car-words.txt,
//    always the ones on the screen now. The rows of a list do not say their words, so they are "row 1", "row 2"...
static void sayWords(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        NSMutableString *out = [NSMutableString string];
        for (UIWindow *window in windows()) {
            CGSize size = window.bounds.size;
            if (size.width < 1 || size.height < 1) continue;
            NSMutableArray<NSNumber *> *rows = [NSMutableArray array];
            void (^say)(CGRect, NSString *) = ^(CGRect box, NSString *words) {
                [out appendFormat:@"%.3f %.3f %@\n", (box.origin.x + box.size.width / 2) / size.width, (box.origin.y + box.size.height / 2) / size.height, words];
            };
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
                say(CGRectMake(0, middle.doubleValue, size.width, 0), [NSString stringWithFormat:@"row %lu", (unsigned long)at + 1]);
            }];
        }
        [out writeToFile:@"/tmp/car-words.txt" atomically:YES encoding:NSUTF8StringEncoding error:nil];
        sayWords();
    });
}

__attribute__((constructor)) static void start(void) {
    if (strcmp(getprogname(), "CarPlayTemplateUIHost") == 0) {
        sayWords();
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
    sayIcons(40);
}
