#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <objc/runtime.h>
#include <math.h>
#include <stdlib.h>

#ifndef DFS_VERSION
#define DFS_VERSION @"1.1.1"
#endif

static NSString *const kDFSLastShownVersionKey = @"DFS_LastShownVersion";
static NSString *const kDFSFontScaleKey        = @"DFS_FontScale";
static NSString *const kDFSProtectBarsKey      = @"DFS_ProtectBars";

static const void *kDFSFontScaledFlagKey = &kDFSFontScaledFlagKey;
static const void *kDFSAttrScaledFlagKey = &kDFSAttrScaledFlagKey;
static const void *kDFSOrigFontKey       = &kDFSOrigFontKey;
static const void *kDFSOrigAttrKey       = &kDFSOrigAttrKey;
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

static BOOL DFSProtectBarsEnabled(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults objectForKey:kDFSProtectBarsKey] == nil) {
        return YES;
    }
    return [defaults boolForKey:kDFSProtectBarsKey];
}

static void DFSSetProtectBarsEnabled(BOOL enabled) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:enabled forKey:kDFSProtectBarsKey];
    [defaults synchronize];
}

static BOOL DFSIsInsideAlert(UIView *view) {
    if (!view) {
        return NO;
    }
    if (view.window && view.window.windowLevel > UIWindowLevelNormal) {
        return YES;
    }
    UIView *cur = view;
    for (int i = 0; i < 12 && cur != nil; i++) {
        NSString *clsName = NSStringFromClass([cur class]);
        if ([clsName containsString:@"AlertController"]) {
            return YES;
        }
        cur = cur.superview;
    }
    return NO;
}

static BOOL DFSIsInsideProtectedBar(UIView *view) {
    if (!DFSProtectBarsEnabled() || !view) {
        return NO;
    }
    UIView *cur = view.superview;
    for (int i = 0; i < 8 && cur != nil; i++) {
        if ([cur isKindOfClass:[UITabBar class]] ||
            [cur isKindOfClass:[UINavigationBar class]]) {
            return YES;
        }
        cur = cur.superview;
    }
    return NO;
}

static UIFont * DFSScaledFontIfNeeded(UIFont *font) {
    if (!font) {
        return nil;
    }
    CGFloat scale = DFSCurrentScale();
    if (fabs(scale - 1.0) < 0.005) {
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
    if (fabs(scale - 1.0) < 0.005) {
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

+ (void)confirmRestartWithTitle:(NSString *)title message:(NSString *)message {
    UIWindow *window = DFSFindKeyWindow();
    UIViewController *topVC = DFSTopViewController(window.rootViewController);
    if (!topVC) {
        return;
    }

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"稍后手动重启" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"立即退出 App"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *action) {
        (void)action;
        exit(0);
    }]];
    [topVC presentViewController:alert animated:YES completion:nil];
}

+ (void)presentCustomScaleAlert {
    UIWindow *window = DFSFindKeyWindow();
    UIViewController *topVC = DFSTopViewController(window.rootViewController);
    if (!topVC) {
        return;
    }

    CGFloat currentPercent = DFSCurrentScale() * 100.0;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"自定义字体比例"
                                                                   message:@"请输入 80 ~ 160 之间的百分比数字（例如 115）"
                                                            preferredStyle:UIAlertControllerStyleAlert];

    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.keyboardType = UIKeyboardTypeDecimalPad;
        textField.placeholder = @"80 ~ 160";
        textField.text = [NSString stringWithFormat:@"%.0f", currentPercent];
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];

    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        (void)action;
        NSString *raw = alert.textFields.firstObject.text ?: @"";
        NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        double percent = [trimmed doubleValue];
        if (trimmed.length == 0 || percent < 80.0 || percent > 160.0) {
            UIAlertController *err = [UIAlertController alertControllerWithTitle:@"输入无效"
                                                                         message:@"请输入 80 到 160 之间的数字"
                                                                  preferredStyle:UIAlertControllerStyleAlert];
            [err addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
            [topVC presentViewController:err animated:YES completion:nil];
            return;
        }
        DFSSetScale((CGFloat)(percent / 100.0));
        NSString *msg = [NSString stringWithFormat:@"已设置字体比例为 %.0f%%，需要重启 App 才能全局生效。", percent];
        [self confirmRestartWithTitle:@"设置已保存" message:msg];
    }]];

    [topVC presentViewController:alert animated:YES completion:nil];
}

+ (void)presentSettingsMenu {
    UIWindow *window = DFSFindKeyWindow();
    UIViewController *topVC = DFSTopViewController(window.rootViewController);
    if (!topVC || [topVC isKindOfClass:[UIAlertController class]]) {
        return;
    }

    CGFloat current = DFSCurrentScale();
    BOOL protectBars = DFSProtectBarsEnabled();
    NSString *title = [NSString stringWithFormat:@"DoubanFontScale v%@", DFS_VERSION];
    NSString *message = [NSString stringWithFormat:@"当前字体比例：%.0f%%\n修改比例或开关后，重启 App 即可全局生效", current * 100.0];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleActionSheet];

    NSArray<NSNumber *> *scales = @[@(1.0), @(1.1), @(1.15), @(1.2), @(1.3), @(1.4)];
    for (NSNumber *s in scales) {
        CGFloat val = (CGFloat)s.doubleValue;
        BOOL isSelected = fabs(val - current) < 0.005;
        NSString *itemTitle = [NSString stringWithFormat:@"%@ %.0f%%%@",
                               isSelected ? @"✅" : @"⬜",
                               val * 100.0,
                               fabs(val - 1.0) < 0.005 ? @"（默认）" : @""];
        [alert addAction:[UIAlertAction actionWithTitle:itemTitle
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
            (void)action;
            DFSSetScale(val);
            NSString *msg = [NSString stringWithFormat:@"已设置字体比例为 %.0f%%，需要重启 App 才能全局生效。", val * 100.0];
            [self confirmRestartWithTitle:@"设置已保存" message:msg];
        }]];
    }

    [alert addAction:[UIAlertAction actionWithTitle:@"✏️ 自定义比例..."
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        (void)action;
        [self presentCustomScaleAlert];
    }]];

    NSString *protectTitle = [NSString stringWithFormat:@"%@ 保护导航栏与底部栏（防截断）", protectBars ? @"✅" : @"⬜"];
    [alert addAction:[UIAlertAction actionWithTitle:protectTitle
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        (void)action;
        DFSSetProtectBarsEnabled(!protectBars);
        [self confirmRestartWithTitle:@"设置已保存"
                              message:@"导航栏与底部栏保护开关已切换，重启 App 后完全生效。"];
    }]];

    [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];

    if (alert.popoverPresentationController) {
        alert.popoverPresentationController.sourceView = topVC.view;
        alert.popoverPresentationController.sourceRect = CGRectMake(topVC.view.bounds.size.width / 2.0, topVC.view.bounds.size.height / 2.0, 1, 1);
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

#pragma mark - UILabel / UITextView / UITextField / WKWebView Hook

@implementation UILabel (DoubanFontScale)

- (void)dfs_setFont:(UIFont *)font {
    if (self.tag == kDFSToastLabelTag || DFSIsInsideAlert(self) || DFSIsInsideProtectedBar(self)) {
        [self dfs_setFont:font];
        return;
    }
    if (self.window == nil && font && ![objc_getAssociatedObject(font, kDFSFontScaledFlagKey) boolValue]) {
        objc_setAssociatedObject(self, kDFSOrigFontKey, font, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [self dfs_setFont:DFSScaledFontIfNeeded(font)];
}

- (void)dfs_setAttributedText:(NSAttributedString *)attributedText {
    if (self.tag == kDFSToastLabelTag || DFSIsInsideAlert(self) || DFSIsInsideProtectedBar(self)) {
        [self dfs_setAttributedText:attributedText];
        return;
    }
    if (self.window == nil && attributedText && ![objc_getAssociatedObject(attributedText, kDFSAttrScaledFlagKey) boolValue]) {
        objc_setAssociatedObject(self, kDFSOrigAttrKey, attributedText, OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
    [self dfs_setAttributedText:DFSScaledAttributedStringIfNeeded(attributedText)];
}

- (void)dfs_didMoveToWindow {
    [self dfs_didMoveToWindow];
    if (self.window) {
        if (self.tag != kDFSToastLabelTag && (DFSIsInsideAlert(self) || DFSIsInsideProtectedBar(self))) {
            UIFont *origFont = objc_getAssociatedObject(self, kDFSOrigFontKey);
            if (origFont && [objc_getAssociatedObject(self.font, kDFSFontScaledFlagKey) boolValue]) {
                [self dfs_setFont:origFont];
            }
            NSAttributedString *origAttr = objc_getAssociatedObject(self, kDFSOrigAttrKey);
            if (origAttr && [objc_getAssociatedObject(self.attributedText, kDFSAttrScaledFlagKey) boolValue]) {
                [self dfs_setAttributedText:origAttr];
            }
        }
        objc_setAssociatedObject(self, kDFSOrigFontKey, nil, OBJC_ASSOCIATION_ASSIGN);
        objc_setAssociatedObject(self, kDFSOrigAttrKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }
}

@end

@implementation UITextView (DoubanFontScale)

- (void)dfs_setFont:(UIFont *)font {
    if (DFSIsInsideAlert(self)) {
        [self dfs_setFont:font];
        return;
    }
    [self dfs_setFont:DFSScaledFontIfNeeded(font)];
}

- (void)dfs_setAttributedText:(NSAttributedString *)attributedText {
    if (DFSIsInsideAlert(self)) {
        [self dfs_setAttributedText:attributedText];
        return;
    }
    [self dfs_setAttributedText:DFSScaledAttributedStringIfNeeded(attributedText)];
}

@end

@implementation UITextField (DoubanFontScale)

- (void)dfs_setFont:(UIFont *)font {
    if (DFSIsInsideAlert(self)) {
        [self dfs_setFont:font];
        return;
    }
    [self dfs_setFont:DFSScaledFontIfNeeded(font)];
}

- (void)dfs_setAttributedText:(NSAttributedString *)attributedText {
    if (DFSIsInsideAlert(self)) {
        [self dfs_setAttributedText:attributedText];
        return;
    }
    [self dfs_setAttributedText:DFSScaledAttributedStringIfNeeded(attributedText)];
}

@end

@implementation WKWebView (DoubanFontScale)

- (instancetype)dfs_initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration *)configuration {
    CGFloat scale = DFSCurrentScale();
    if (fabs(scale - 1.0) >= 0.005 && configuration) {
        NSString *js = [NSString stringWithFormat:@"document.documentElement.style.setProperty('-webkit-text-size-adjust', '%.0f%%', 'important');", scale * 100.0];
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
        DFSSwizzleMethod([UILabel class], @selector(didMoveToWindow), @selector(dfs_didMoveToWindow));
        DFSSwizzleMethod([UITextView class], @selector(setFont:), @selector(dfs_setFont:));
        DFSSwizzleMethod([UITextView class], @selector(setAttributedText:), @selector(dfs_setAttributedText:));
        DFSSwizzleMethod([UITextField class], @selector(setFont:), @selector(dfs_setFont:));
        DFSSwizzleMethod([UITextField class], @selector(setAttributedText:), @selector(dfs_setAttributedText:));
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
