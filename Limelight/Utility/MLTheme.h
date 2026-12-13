//
//  MLTheme.h
//  Moonlight
//
//  Shared colors, gradients and feedback helpers for the app's dark theme.
//  Header-only so it can be used without changing the Xcode project.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

static inline UIColor *MLColorHex(uint32_t hex, CGFloat alpha) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0
                           green:((hex >> 8) & 0xFF) / 255.0
                            blue:(hex & 0xFF) / 255.0
                           alpha:alpha];
}

// Palette
static inline UIColor *MLBackgroundColor(void)     { return MLColorHex(0x0F0F23, 1.0); }
static inline UIColor *MLBackgroundTopColor(void)  { return MLColorHex(0x1B1640, 1.0); }
static inline UIColor *MLCardColor(void)           { return MLColorHex(0x1E1C35, 1.0); }
static inline UIColor *MLCardRaisedColor(void)     { return MLColorHex(0x2A2748, 1.0); }
static inline UIColor *MLBorderColor(void)         { return [UIColor colorWithWhite:1.0 alpha:0.08]; }
static inline UIColor *MLPrimaryColor(void)        { return MLColorHex(0x7C3AED, 1.0); }
static inline UIColor *MLTintColor(void)           { return MLColorHex(0xA78BFA, 1.0); }
static inline UIColor *MLAccentColor(void)         { return MLColorHex(0xF43F5E, 1.0); }
static inline UIColor *MLTextColor(void)           { return MLColorHex(0xF1F5F9, 1.0); }
static inline UIColor *MLMutedTextColor(void)      { return MLColorHex(0x94A3B8, 1.0); }
static inline UIColor *MLOnlineColor(void)         { return MLColorHex(0x22C55E, 1.0); }
static inline UIColor *MLWarningColor(void)        { return MLColorHex(0xF59E0B, 1.0); }
static inline UIColor *MLErrorColor(void)          { return MLColorHex(0xEF4444, 1.0); }

static inline CAGradientLayer *MLMakeBackgroundGradient(void) {
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.colors = @[(id)MLBackgroundTopColor().CGColor, (id)MLBackgroundColor().CGColor, (id)MLBackgroundColor().CGColor];
    gradient.locations = @[@0.0, @0.45, @1.0];
    gradient.startPoint = CGPointMake(0.5, 0.0);
    gradient.endPoint = CGPointMake(0.5, 1.0);
    return gradient;
}

static inline CAGradientLayer *MLMakeAccentGradient(void) {
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.colors = @[(id)MLColorHex(0x8B5CF6, 1.0).CGColor, (id)MLColorHex(0x4F46E5, 1.0).CGColor];
    gradient.startPoint = CGPointMake(0.0, 0.0);
    gradient.endPoint = CGPointMake(1.0, 1.0);
    return gradient;
}

static inline UIFont *MLRoundedFont(CGFloat size, UIFontWeight weight) {
    UIFont *font = [UIFont systemFontOfSize:size weight:weight];
    UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    return descriptor != nil ? [UIFont fontWithDescriptor:descriptor size:size] : font;
}

// Haptics are not available on tvOS
static inline void MLHapticTap(void) {
#if !TARGET_OS_TV
    UIImpactFeedbackGenerator *generator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [generator impactOccurred];
#endif
}

static inline void MLHapticSelection(void) {
#if !TARGET_OS_TV
    UISelectionFeedbackGenerator *generator = [[UISelectionFeedbackGenerator alloc] init];
    [generator selectionChanged];
#endif
}

// Spring press feedback; respects Reduce Motion
static inline void MLAnimatePress(UIView *view, BOOL pressed) {
    CGAffineTransform target = pressed ? CGAffineTransformMakeScale(0.95, 0.95) : CGAffineTransformIdentity;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.15 animations:^{
            view.alpha = pressed ? 0.75 : 1.0;
        }];
        return;
    }
    [UIView animateWithDuration:pressed ? 0.15 : 0.35
                          delay:0
         usingSpringWithDamping:pressed ? 1.0 : 0.55
          initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        view.transform = target;
    } completion:nil];
}

NS_ASSUME_NONNULL_END
