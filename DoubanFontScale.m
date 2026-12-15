#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <objc/runtime.h>

#ifndef DFS_VERSION
#define DFS_VERSION @"1.0.0"
#endif

static NSString *const kDFSLastShownVersionKey = @"DFS_LastShownVersion";
static NSString *const kDFSFontScaleKey        = @"DFS_FontScale";

static const void *kDFSFontScaledFlagKey = &kDFSFontScaledFlagKey;
static const void *kDFSAttrScaledFlagKey = &kDFSAttrScaledFlagKey;
static const NSInteger kDFSToastLabelTag = 952801;

#pragma mark - 缩放配置读写

static CGFloat DFSCurrentScale(void) {
    double scale = [[NSUserDefaults standardUserDefaults] doubleForKey:kDFSFontScaleKey];
    if (scale < 0.8 || scale > 1.6) {
        return 1.0;
    }
    return (CGFloat)scale;
}

static void DFSSetScale(CGFloat scale) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setDouble:(double)scale forKey:kDFSFontScaleKey];
    [defaults synchronize];
}

static UIFont * DFSScaledFontIfNeeded(UIFont *font) {
    if (!font) {
        return nil;
    }
    CGFloat scale = DFSCurrentScale();
    if (fabs(scale - 1.0) < 0.01) {
        return font;
    }
    if ([objc_getAssociatedObject(font, kDFSFontScaledFlagKey) boolValue]) {
        return font;
    }
    CGFloat targetSize = round(font.pointSize * scale * 10.0) / 10.0;
    UIFont *scaledFont = [font fontWithSize:targetSize];
    if (scaledFont) {
        objc_setAssociatedObject(scaledFont, kDFSFontScaledFlagKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return scaledFont;
    }
    return font;
}

static NSAttributedString * DFSScaledAttributedStringIfNeeded(NSAttributedString *attrStr) {
    if (!attrStr || attrStr.length == 0) {
        return attrStr;
    }
    CGFloat scale = DFSCurrentScale();
    if (fabs(scale - 1.0) < 0.01) {
        return attrStr;
    }
    if ([objc_getAssociatedObject(attrStr, kDFSAttrScaledFlagKey) boolValue]) {
        return attrStr;
    }

    NSMutableAttributedString *mutableAttr = [attrStr mutableCopy];
    [mutableAttr enumerateAttribute:NSFontAttributeName
                            inRange:NSMakeRange(0, mutableAttr.length)
                            options:0
                         usingBlock:^(id value, NSRange range, BOOL *stop) {
        (void)stop;
        if ([value isKindOfClass:[UIFont class]]) {
            UIFont *scaled = DFSScaledFontIfNeeded((UIFont *)value);
            if (scaled) {
                [mutableAttr addAttribute:NSFontAttributeName value:scaled range:range];
            }
        }
    }];

    NSAttributedString *result = [mutableAttr copy];
    objc_setAssociatedObject(result, kDFSAttrScaledFlagKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}

#pragma mark - 窗口与弹窗菜单（双指长按）

static UIWindow * DFSFindKeyWindow(void) {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (scene.activationState == UISceneActivationStateForegroundActive &&
            [scene isKindOfClass:[UIWindowScene class]]) {
            UIWindowScene *windowScene = (UIWindowScene *)scene;
            for (UIWindow *window in windowScene.windows) {
                if (window.isKeyWindow) {
                    return window;
                }
            }
            if (windowScene.windows.firstObject) {
                return windowScene.windows.firstObject;
            }
        }
    }
    return nil;
}

static UIViewController * DFSTopViewController(UIViewController *root) {
    if (root.presentedViewController) {
        return DFSTopViewController(root.presentedViewController);
    }
    if ([root isKindOfClass:[UINavigationController class]]) {
        return DFSTopViewController(((UINavigationController *)root).visibleViewController);
    }
    if ([root isKindOfClass:[UITabBarController class]]) {
        return DFSTopViewController(((UITabBarController *)root).selectedViewController);
    }
    return root;
}

@interface DFSMenuPresenter : NSObject
+ (void)presentSettingsMenu;
+ (void)handleLongPress:(UILongPressGestureRecognizer *)gesture;
@end

@implementation DFSMenuPresenter

+ (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [self presentSettingsMenu];
    }
}

+ (void)presentSettingsMenu {
    UIWindow *window = DFSFindKeyWindow();
    UIViewController *topVC = DFSTopViewController(window.rootViewController);
    if (!topVC || [topVC isKindOfClass:[UIAlertController class]]) {
        return;
    }

    CGFloat current = DFSCurrentScale();
    NSString *title = [NSString stringWithFormat:@"DoubanFontScale v%@", DFS_VERSION];
    NSString *message = [NSString stringWithFormat:@"当前字体比例：%.0f%%\n选择新比例后，重启 App 即可全局生效", current * 100.0];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleActionSheet];

    NSArray<NSNumber *> *scales = @[@(1.0), @(1.1), @(1.15), @(1.2), @(1.3), @(1.4)];
    for (NSNumber *s in scales) {
        CGFloat val = (CGFloat)s.doubleValue;
        BOOL isSelected = fabs(val - current) < 0.01;
        NSString *itemTitle = [NSString stringWithFormat:@"%@ %.0f%%%@",
                               isSelected ? @"✅" : @"⬜",
                               val * 100.0,
                               fabs(val - 1.0) < 0.01 ? @"（默认）" : @""];
        [alert addAction:[UIAlertAction actionWithTitle:itemTitle
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
            (void)action;
            DFSSetScale(val);
        }]];
    }

    [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];

    if (alert.popoverPresentationController) {
        alert.popoverPresentationController.sourceView = topVC.view;
        alert.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(topVC.view.bounds), CGRectGetMidY(topVC.view.bounds), 1, 1);
        alert.popoverPresentationController.permittedArrowDirections = 0;
    }

    [topVC presentViewController:alert animated:YES completion:nil];
}

@end

static void DFSInstallGestureIfNeeded(void) {
    static NSHashTable<UIWindow *> *installedWindows = nil;
    if (!installedWindows) {
        installedWindows = [NSHashTable weakObjectsHashTable];
    }
    UIWindow *window = DFSFindKeyWindow();
    if (!window || [installedWindows containsObject:window]) {
        return;
    }
    [installedWindows addObject:window];

    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[DFSMenuPresenter class]
                                                                                     action:@selector(handleLongPress:)];
    lp.numberOfTouchesRequired = 2;
    lp.minimumPressDuration = 0.8;
    lp.cancelsTouchesInView = NO;
    lp.delaysTouchesBegan = NO;
    [window addGestureRecognizer:lp];
}

#pragma mark - 首次启动轻提示

static void DFSShowFirstLaunchToastIfNeeded(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *lastVersion = [defaults stringForKey:kDFSLastShownVersionKey];
    if ([lastVersion isEqualToString:DFS_VERSION]) {
        return;
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIWindow *window = DFSFindKeyWindow();
        if (!window) {
            return;
        }
        DFSInstallGestureIfNeeded();
        [defaults setObject:DFS_VERSION forKey:kDFSLastShownVersionKey];

        UILabel *toast = [[UILabel alloc] init];
        toast.tag = kDFSToastLabelTag;
        toast.text = [NSString stringWithFormat:@"DoubanFontScale v%@ 已启用（双指长按调字号）", DFS_VERSION];
        toast.textColor = [UIColor whiteColor];
        toast.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.8];
        toast.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        toast.textAlignment = NSTextAlignmentCenter;
        toast.layer.cornerRadius = 16;
        toast.layer.masksToBounds = YES;
        toast.alpha = 0.0;

        CGSize textSize = [toast.text sizeWithAttributes:@{NSFontAttributeName: toast.font}];
        CGFloat width = MIN(window.bounds.size.width - 32, textSize.width + 28);
        CGFloat height = 32;
        CGFloat bottomInset = window.safeAreaInsets.bottom;
        toast.frame = CGRectMake((window.bounds.size.width - width) / 2.0,
                                 window.bounds.size.height - bottomInset - height - 36,
                                 width,
                                 height);
        [window addSubview:toast];

        [UIView animateWithDuration:0.25 animations:^{
            toast.alpha = 1.0;
        } completion:^(BOOL finished) {
            (void)finished;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [UIView animateWithDuration:0.3 animations:^{
                    toast.alpha = 0.0;
                } completion:^(BOOL done) {
                    (void)done;
                    [toast removeFromSuperview];
                }];
            });
        }];
    });
}

#pragma mark - Method Swizzling 辅助

static void DFSSwizzleMethod(Class cls, SEL origSel, SEL swizSel) {
    Method origMethod = class_getInstanceMethod(cls, origSel);
    Method swizMethod = class_getInstanceMethod(cls, swizSel);
    if (!origMethod || !swizMethod) {
        return;
    }
    if (class_addMethod(cls, origSel, method_getImplementation(swizMethod), method_getTypeEncoding(swizMethod))) {
        class_replaceMethod(cls, swizSel, method_getImplementation(origMethod), method_getTypeEncoding(origMethod));
    } else {
        method_exchangeImplementations(origMethod, swizMethod);
    }
}

#pragma mark - UILabel / UITextView / WKWebView Hook

@implementation UILabel (DoubanFontScale)

- (void)dfs_setFont:(UIFont *)font {
    if (self.tag == kDFSToastLabelTag) {
        [self dfs_setFont:font];
        return;
    }
    [self dfs_setFont:DFSScaledFontIfNeeded(font)];
}

- (void)dfs_setAttributedText:(NSAttributedString *)attributedText {
    if (self.tag == kDFSToastLabelTag) {
        [self dfs_setAttributedText:attributedText];
        return;
    }
    [self dfs_setAttributedText:DFSScaledAttributedStringIfNeeded(attributedText)];
}

@end

@implementation UITextView (DoubanFontScale)

- (void)dfs_setFont:(UIFont *)font {
    [self dfs_setFont:DFSScaledFontIfNeeded(font)];
}

- (void)dfs_setAttributedText:(NSAttributedString *)attributedText {
    [self dfs_setAttributedText:DFSScaledAttributedStringIfNeeded(attributedText)];
}

@end

@implementation WKWebView (DoubanFontScale)

- (instancetype)dfs_initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration *)configuration {
    CGFloat scale = DFSCurrentScale();
    if (fabs(scale - 1.0) >= 0.01 && configuration) {
        NSString *js = [NSString stringWithFormat:@"document.documentElement.style.webkitTextSizeAdjust = '%.0f%%';", scale * 100.0];
        WKUserScript *script = [[WKUserScript alloc] initWithSource:js
                                                      injectionTime:WKUserScriptInjectionTimeAtDocumentEnd
                                                   forMainFrameOnly:NO];
        [configuration.userContentController addUserScript:script];
    }
    return [self dfs_initWithFrame:frame configuration:configuration];
}

@end

#pragma mark - 生命周期入口

@interface DFSAppStateObserver : NSObject
@end

@implementation DFSAppStateObserver

+ (void)load {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        DFSSwizzleMethod([UILabel class], @selector(setFont:), @selector(dfs_setFont:));
        DFSSwizzleMethod([UILabel class], @selector(setAttributedText:), @selector(dfs_setAttributedText:));
        DFSSwizzleMethod([UITextView class], @selector(setFont:), @selector(dfs_setFont:));
        DFSSwizzleMethod([UITextView class], @selector(setAttributedText:), @selector(dfs_setAttributedText:));
        DFSSwizzleMethod([WKWebView class], @selector(initWithFrame:configuration:), @selector(dfs_initWithFrame:configuration:));
    });

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserverForName:UIApplicationDidFinishLaunchingNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
        (void)note;
        DFSShowFirstLaunchToastIfNeeded();
    }];

    [center addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
        (void)note;
        DFSInstallGestureIfNeeded();
    }];
}

@end
