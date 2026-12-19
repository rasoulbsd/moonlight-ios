//
//  MLTheme.h
//  Moonlight
//
//  Shared colors and feedback helpers for the app's dark theme.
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

// Palette: neutral grey surfaces, three text roles and one amber accent, from the sun in the icon.
// The same values as the web app. Color otherwise belongs to the dawn scene on the PC cards.
static inline UIColor *MLBackgroundColor(void)     { return MLColorHex(0x141415, 1.0); }
static inline UIColor *MLCardColor(void)           { return MLColorHex(0x1B1B1D, 1.0); }
static inline UIColor *MLCardRaisedColor(void)     { return MLColorHex(0x262628, 1.0); }
static inline UIColor *MLBorderColor(void)         { return MLColorHex(0xEDEDED, 0.09); }
static inline UIColor *MLTextColor(void)           { return MLColorHex(0xEDEDED, 1.0); }
static inline UIColor *MLSecondaryTextColor(void)  { return MLColorHex(0xA9A9AE, 1.0); }
static inline UIColor *MLMutedTextColor(void)      { return MLColorHex(0x8B8B91, 1.0); }
// Selection, switches, sliders and the one thing that is running
static inline UIColor *MLAccentColor(void)         { return MLColorHex(0xF0A040, 1.0); }
static inline UIColor *MLOnlineColor(void)         { return MLColorHex(0x4CC38A, 1.0); }
static inline UIColor *MLWarningColor(void)        { return MLColorHex(0xF0A040, 1.0); }
static inline UIColor *MLErrorColor(void)          { return MLColorHex(0xE5686B, 1.0); }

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

// The one easing curve of the app (the same as in the web app)
static inline UICubicTimingParameters *MLEasing(void) {
    return [[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(0.22, 1.0) controlPoint2:CGPointMake(0.36, 1.0)];
}

// Press feedback; respects Reduce Motion
static inline void MLAnimatePress(UIView *view, BOOL pressed) {
    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    UIViewPropertyAnimator *animator = [[UIViewPropertyAnimator alloc] initWithDuration:0.18 timingParameters:MLEasing()];
    [animator addAnimations:^{
        if (reduceMotion) {
            view.alpha = pressed ? 0.75 : 1.0;
        }
        else {
            view.transform = pressed ? CGAffineTransformMakeScale(0.98, 0.98) : CGAffineTransformIdentity;
        }
    }];
    [animator startAnimation];
}

NS_ASSUME_NONNULL_END
