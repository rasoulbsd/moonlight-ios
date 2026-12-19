//
//  LoadingFrameViewController.m
//  Moonlight
//
//  Created by Diego Waxemberg on 2/24/15.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import "LoadingFrameViewController.h"
#import "../Utility/MLTheme.h"

@implementation LoadingFrameViewController {
    BOOL presented;
};

- (void)viewDidLoad {
    [super viewDidLoad];
#if !TARGET_OS_TV
    // Frosted backdrop with a compact HUD instead of a flat dimmed screen
    self.view.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.25];
    UIVisualEffectView* blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
    blur.frame = self.view.bounds;
    blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view insertSubview:blur atIndex:0];

    UIView* hud = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 132, 132)];
    hud.tag = 0x4D4C;
    hud.backgroundColor = [MLCardColor() colorWithAlphaComponent:0.92];
    hud.layer.cornerRadius = 16;
    hud.layer.cornerCurve = kCACornerCurveContinuous;
    hud.layer.borderWidth = 1;
    hud.layer.borderColor = MLBorderColor().CGColor;
    hud.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    UILabel* label = [[UILabel alloc] initWithFrame:CGRectMake(0, 88, 132, 22)];
    label.text = @"Connecting";
    label.textAlignment = NSTextAlignmentCenter;
    label.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    label.textColor = MLTextColor();
    [hud addSubview:label];
    [self.view insertSubview:hud belowSubview:self.loadingSpinner];
    self.loadingSpinner.color = MLAccentColor();
    self.view.accessibilityLabel = @"Connecting";
#endif
    // center the loading spinner
    self.loadingSpinner.center = CGPointMake(self.view.frame.size.width / 2, self.view.frame.size.height / 2);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // keep the loading spinner centered if our size changes
    self.loadingSpinner.center = CGPointMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2);
#if !TARGET_OS_TV
    UIView* hud = [self.view viewWithTag:0x4D4C];
    hud.center = CGPointMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2 + 14);
    self.loadingSpinner.center = CGPointMake(hud.center.x, hud.frame.origin.y + 52);
#endif
}

- (UIViewController*) activeViewController {
    UIWindow *window = self.view.window;
    if (window == nil) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *windowScene = (UIWindowScene*)scene;
                window = windowScene.keyWindow ?: windowScene.windows.firstObject;
                if (window != nil) {
                    break;
                }
            }
        }
    }
    UIViewController *topController = window.rootViewController;
    
    while (topController.presentedViewController) {
        topController = topController.presentedViewController;
    }
    
    return topController;
}

- (void)showLoadingFrame:(void (^)(void))completion {
    if (!presented) {
        Log(LOG_I, @"Loading frame presenting start");
        presented = YES;
        [[self activeViewController] presentViewController:self animated:NO completion:^{
            Log(LOG_I, @"Loading frame presenting complete");
            if (completion) {
                completion();
            }
        }];
    }
    else if (completion) {
        Log(LOG_E, @"Loading frame already shown!");
        completion();
    }
}

- (void)dismissLoadingFrame:(void (^)(void))completion {
    if (presented) {
        Log(LOG_I, @"Loading frame hiding start");
        [self dismissViewControllerAnimated:NO completion:^{
            Log(LOG_I, @"Loading frame hiding complete");
            
            // Since presented is set to NO here rather than
            // immediately in dismissLoadingFrame, we may
            // falsely avoid displaying the loading frame if
            // a dismiss is in progress while attempting to show
            // the frame. That's preferable to crashing due to
            // displaying the same VC twice though.
            //
            // This scenario can happen if the app is suspended
            // while the dismiss is in progress then on resume
            // it attempts to display it again before the dismiss
            // completes. It can be reproduced by rapidly pressing
            // Home and switching back to Moonlight while in the app grid.
            // It reproduces more easily if the VC transitions are animated.
            self->presented = NO;
            
            if (completion) {
                completion();
            }
        }];
    }
    else if (completion) {
        completion();
    }
}

- (BOOL)isShown {
    return presented;
}

@end
