//
//  UIAppView.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/22/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "UIAppView.h"
#import "AppAssetManager.h"
#import "Utility/MLTheme.h"

static const float REFRESH_CYCLE = 1.0f;

@implementation UIAppView {
    TemporaryApp* _app;
    UILabel* _appLabel;
    UIImageView* _appOverlay;
    UIImageView* _appImage;
    NSCache* _artCache;
    id<AppCallback> _callback;
#if !TARGET_OS_TV
    UIImageView* _placeholderIcon;
    UIView* _runningBadge;
    UIView* _nameBar;
#endif
}

static UIImage* noImage;

- (id) initWithApp:(TemporaryApp*)app cache:(NSCache*)cache andCallback:(id<AppCallback>)callback {
    self = [super init];
    _app = app;
    _callback = callback;
    _artCache = cache;
    
    // Cache the NoAppImage ourselves to avoid
    // having to load it each time
    if (noImage == nil) {
        noImage = [UIImage imageNamed:@"NoAppImage"];
    }
        
#if TARGET_OS_TV
    self.frame = CGRectMake(0, 0, 200, 265);
#else
    self.frame = CGRectMake(0, 0, 150, 200);
#endif
    
    [self setAlpha:app.hidden ? 0.4 : 1.0];
    
    _appImage = [[UIImageView alloc] initWithFrame:self.frame];
    [_appImage setImage:noImage];
    [self addSubview:_appImage];
    
    // Use UIContextMenuInteraction on iOS and a standard UILongPressGestureRecognizer
    // on tvOS.
#if !TARGET_OS_TV
    UIContextMenuInteraction* rightClickInteraction = [[UIContextMenuInteraction alloc] initWithDelegate:self];
    [self addInteraction:rightClickInteraction];
#else
    UILongPressGestureRecognizer* longPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(appLongClicked:)];
    [self addGestureRecognizer:longPressRecognizer];
#endif
    
    [self addTarget:self action:@selector(appClicked:) forControlEvents:UIControlEventPrimaryActionTriggered];
    
    [self addTarget:self action:@selector(buttonSelected:) forControlEvents:UIControlEventTouchDown];
    [self addTarget:self action:@selector(buttonDeselected:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    
#if TARGET_OS_TV
    _appImage.adjustsImageWhenAncestorFocused = YES;
#else
    // Rasterizing the cell layer increases rendering performance by quite a bit
    // but we want it unrasterized for tvOS where it must be scaled.
    self.layer.shouldRasterize = YES;
    self.layer.rasterizationScale = [UIScreen mainScreen].scale;
    self.layer.cornerRadius = 12.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    self.backgroundColor = MLCardColor();
    self.layer.borderWidth = 1.0;
    self.layer.borderColor = MLBorderColor().CGColor;
    _appImage.contentMode = UIViewContentModeScaleAspectFill;
    _appImage.clipsToBounds = YES;

    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = app.name;
    self.accessibilityHint = @"Starts streaming. Touch and hold for more options.";
    self.focusEffect = [UIFocusHaloEffect effectWithRoundedRect:self.bounds
                                                  cornerRadius:self.layer.cornerRadius
                                                         curve:kCACornerCurveContinuous];
    [self registerForTraitChanges:@[[UITraitDisplayScale class]] withAction:@selector(updateRasterizationScale)];

    // Allow the button style to change when moused over
    self.pointerInteractionEnabled = YES;
#endif
    
    [self updateAppImage];
    
    return self;
}

- (void)didMoveToSuperview {
    // Start our update loop when we are added to our cell
    if (self.superview != nil) {
        [self updateLoop];
    }
}

#if !TARGET_OS_TV
- (void)updateRasterizationScale {
    CGFloat scale = (self.window.windowScene.screen ?: self.window.screen).scale;
    if (scale <= 0) {
        scale = self.traitCollection.displayScale;
    }
    if (scale > 0) {
        self.layer.rasterizationScale = scale;
    }
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window != nil) {
        [self updateRasterizationScale];
    }
}
#endif

- (void) appClicked:(UIView *)view {
    MLHapticTap();
    [_callback appClicked:_app view:view];
}

- (void) appLongClicked:(UILongPressGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [_callback appLongClicked:_app view:self];
    }
}

#if !TARGET_OS_TV
- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location {
    // We don't want to trigger the primary action at this point, so cancel
    // tracking touch on this view now. This will also have the (intended)
    // effect of removing the touch highlight on this view.
    [self cancelTrackingWithEvent:nil];
    MLAnimatePress(self.superview ?: self, NO);
    MLHapticSelection();
    
    [_callback appLongClicked:_app view:self];
    return nil;
}
#endif

- (void) updateAppImage {
    if (_appOverlay != nil) {
        [_appOverlay removeFromSuperview];
        _appOverlay = nil;
    }
    if (_appLabel != nil) {
        [_appLabel removeFromSuperview];
        _appLabel = nil;
    }
#if !TARGET_OS_TV
    [_placeholderIcon removeFromSuperview];
    _placeholderIcon = nil;
    [_nameBar removeFromSuperview];
    _nameBar = nil;
    [_runningBadge removeFromSuperview];
    _runningBadge = nil;
    self.layer.borderColor = MLBorderColor().CGColor;
    self.layer.borderWidth = 1.0;
#endif
    
    BOOL noAppImage = false;
    
    // First check the memory cache
    UIImage* appImage = [_artCache objectForKey:_app];
    if (appImage == nil) {
        // Next try to load from the on disk cache
        appImage = [UIImage imageWithContentsOfFile:[AppAssetManager boxArtPathForApp:_app]];
        if (appImage != nil) {
            [_artCache setObject:appImage forKey:_app];
        }
    }
    
    if (appImage != nil) {
        // This size of image might be blank image received from GameStream.
        // TODO: Improve no-app image detection
        if (!(appImage.size.width == 130.f && appImage.size.height == 180.f) && // GFE 2.0
            !(appImage.size.width == 628.f && appImage.size.height == 888.f)) { // GFE 3.0
            [_appImage setImage:appImage];
        } else {
            noAppImage = true;
        }
    } else {
        noAppImage = true;
    }
    
#if !TARGET_OS_TV
    BOOL running = [_app.id isEqualToString:_app.host.currentGame];
    if (running) {
        // An outline and a small label, so the picture stays visible
        self.layer.borderColor = MLAccentColor().CGColor;
        self.layer.borderWidth = 2.0;
        _runningBadge = [self makeRunningBadge];
        self.accessibilityValue = @"Running";
    }
    else {
        self.accessibilityValue = nil;
    }

    if (noAppImage) {
        [_appImage setImage:nil];
        _placeholderIcon = [[UIImageView alloc] init];
        UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:32 weight:UIImageSymbolWeightLight];
        _placeholderIcon.image = [UIImage systemImageNamed:@"gamecontroller" withConfiguration:config];
        _placeholderIcon.tintColor = MLMutedTextColor();
        _placeholderIcon.contentMode = UIViewContentModeCenter;
        _placeholderIcon.frame = CGRectMake(0, 0, _appImage.frame.size.width, _appImage.frame.size.height * 0.8);
        [self addSubview:_placeholderIcon];
    }
    [self addNameBar];
    if (_runningBadge != nil) {
        [self addSubview:_runningBadge];
    }
#else
    if ([_app.id isEqualToString:_app.host.currentGame]) {
        // Only create the app overlay if needed
        _appOverlay = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"Play"]];
        _appOverlay.layer.shadowColor = [UIColor blackColor].CGColor;
        _appOverlay.layer.shadowOffset = CGSizeMake(0, 0);
        _appOverlay.layer.shadowOpacity = 1;
        _appOverlay.layer.shadowRadius = 4.0;
        _appOverlay.contentMode = UIViewContentModeScaleAspectFit;
    }
    
    if (noAppImage) {
        _appLabel = [[UILabel alloc] init];
        [_appLabel setTextColor:[UIColor whiteColor]];
        [_appLabel setText:_app.name];
        [_appLabel setFont:[UIFont systemFontOfSize:24]];
        [_appLabel setBaselineAdjustment:UIBaselineAdjustmentAlignCenters];
        [_appLabel setTextAlignment:NSTextAlignmentCenter];
        [_appLabel setLineBreakMode:NSLineBreakByWordWrapping];
        [_appLabel setNumberOfLines:0];
    }
    
    [self positionSubviews];
    
    [_appImage.overlayContentView addSubview:_appLabel];
    [_appImage.overlayContentView addSubview:_appOverlay];
#endif
}

- (void) buttonSelected:(id)sender {
#if TARGET_OS_TV
    _appImage.layer.opacity = 0.5f;
#else
    // Our own transform scales the tile into its cell, so animate the cell content
    MLAnimatePress(self.superview ?: self, YES);
#endif
}
- (void) buttonDeselected:(id)sender {
#if TARGET_OS_TV
    _appImage.layer.opacity = 1.0f;
#else
    MLAnimatePress(self.superview ?: self, NO);
#endif
}

#if !TARGET_OS_TV
// Pictures can look alike, so every tile has its name in a bar at the bottom
- (void) addNameBar {
    CGSize size = _appImage.frame.size;
    const CGFloat padding = 12;
    UILabel* name = [[UILabel alloc] init];
    name.text = _app.name;
    name.textColor = MLTextColor();
    name.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    name.numberOfLines = 2;
    name.lineBreakMode = NSLineBreakByTruncatingTail;
    CGFloat nameHeight = ceil([name sizeThatFits:CGSizeMake(size.width - 2 * padding, CGFLOAT_MAX)].height);
    CGFloat height = nameHeight + 2 * 10;

    _nameBar = [[UIView alloc] initWithFrame:CGRectMake(0, size.height - height, size.width, height)];
    _nameBar.userInteractionEnabled = NO;
    _nameBar.backgroundColor = MLCardColor();
    name.frame = CGRectMake(padding, 10, size.width - 2 * padding, nameHeight);
    [_nameBar addSubview:name];
    [self addSubview:_nameBar];
}

- (UIView*) makeRunningBadge {
    UILabel* label = [[UILabel alloc] init];
    label.text = @"Running";
    label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    label.textColor = MLAccentColor();
    label.textAlignment = NSTextAlignmentCenter;
    label.backgroundColor = MLBackgroundColor();
    label.layer.cornerRadius = 6;
    label.layer.masksToBounds = YES;
    [label sizeToFit];
    label.frame = CGRectMake(8, 8, ceil(label.bounds.size.width) + 16, 24);
    label.userInteractionEnabled = NO;
    return label;
}
#endif

- (void) positionSubviews {
    CGFloat padding = 5.f;
    CGSize frameSize = _appImage.frame.size;
    CGPoint center = _appImage.center;
    
    if (_appLabel != nil) {
        if (_appOverlay != nil) {
            _appOverlay.frame = CGRectMake(0, 0, frameSize.width / 3, frameSize.width / 3);
            _appOverlay.center = CGPointMake(frameSize.width / 2, padding + _appOverlay.frame.size.height / 2);
            
            [_appLabel setFrame:CGRectMake(padding, _appOverlay.frame.size.height + padding, frameSize.width - 2 * padding, frameSize.height - _appOverlay.frame.size.height - 2 * padding)];
        }
        else {
            [_appLabel setFrame:CGRectMake(padding, padding, frameSize.width - 2 * padding, frameSize.height - 2 * padding)];
        }
    }
    else if (_appOverlay != nil) {
        _appOverlay.frame = CGRectMake(0, 0, frameSize.width / 2, frameSize.width / 2);
        _appOverlay.center = center;
    }
}

- (void) updateLoop {
    // Stop immediately if the view has been detached
    if (self.superview == nil) {
        return;
    }
    
    // Update the app image if neccessary
#if TARGET_OS_TV
    if ((_appOverlay != nil && ![_app.id isEqualToString:_app.host.currentGame]) ||
        (_appOverlay == nil && [_app.id isEqualToString:_app.host.currentGame])) {
        [self updateAppImage];
    }
#else
    if ((_runningBadge != nil && ![_app.id isEqualToString:_app.host.currentGame]) ||
        (_runningBadge == nil && [_app.id isEqualToString:_app.host.currentGame])) {
        [self updateAppImage];
    }
#endif
    
    // Update opacity if neccessary
    [self setAlpha:_app.hidden ? 0.4 : 1.0];
    
    // Queue the next refresh cycle
    [self performSelector:@selector(updateLoop) withObject:self afterDelay:REFRESH_CYCLE];
}

@end
