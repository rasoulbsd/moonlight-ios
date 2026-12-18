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
    CAGradientLayer* _placeholderGradient;
    UIImageView* _placeholderIcon;
    UIView* _runningBadge;
    UIView* _nameShade;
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
    self.layer.cornerRadius = 16.0;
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
    [_placeholderGradient removeFromSuperlayer];
    _placeholderGradient = nil;
    [_placeholderIcon removeFromSuperview];
    _placeholderIcon = nil;
    [_nameShade removeFromSuperview];
    _nameShade = nil;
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
        // A labeled pill plus an accent outline instead of a large play glyph
        // that hides the box art
        self.layer.borderColor = MLAccentColor().CGColor;
        self.layer.borderWidth = 3.0;
        _runningBadge = [self makeRunningBadge];
        self.accessibilityValue = @"Running";
    }
    else {
        self.accessibilityValue = nil;
    }

    if (noAppImage) {
        [_appImage setImage:nil];
        _placeholderGradient = MLMakeAccentGradient();
        _placeholderGradient.colors = @[(id)MLColorHex(0x312E81, 1.0).CGColor, (id)MLColorHex(0x1E1C35, 1.0).CGColor];
        _placeholderGradient.frame = _appImage.bounds;
        [_appImage.layer insertSublayer:_placeholderGradient atIndex:0];

        _placeholderIcon = [[UIImageView alloc] init];
        UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:40 weight:UIImageSymbolWeightMedium];
        _placeholderIcon.image = [UIImage systemImageNamed:@"gamecontroller.fill" withConfiguration:config];
        _placeholderIcon.tintColor = [MLTintColor() colorWithAlphaComponent:0.9];
        _placeholderIcon.contentMode = UIViewContentModeCenter;

        _appLabel = [[UILabel alloc] init];
        [_appLabel setTextColor:MLTextColor()];
        [_appLabel setText:_app.name];
        [_appLabel setFont:MLRoundedFont(20, UIFontWeightBold)];
        [_appLabel setTextAlignment:NSTextAlignmentCenter];
        [_appLabel setLineBreakMode:NSLineBreakByTruncatingTail];
        [_appLabel setNumberOfLines:3];
        [_appLabel setAdjustsFontSizeToFitWidth:YES];
        [_appLabel setMinimumScaleFactor:0.7];
    }
    else {
        [self addNameOverPicture];
    }

    CGSize frameSize = _appImage.frame.size;
    CGFloat padding = 12.f;
    if (_placeholderIcon != nil) {
        _placeholderIcon.frame = CGRectMake(0, frameSize.height * 0.22, frameSize.width, 52);
        [_appLabel setFrame:CGRectMake(padding, CGRectGetMaxY(_placeholderIcon.frame) + 10, frameSize.width - 2 * padding, frameSize.height * 0.4)];
        [_appLabel sizeToFit];
        _appLabel.frame = CGRectMake(padding, CGRectGetMaxY(_placeholderIcon.frame) + 10, frameSize.width - 2 * padding, MIN(_appLabel.frame.size.height, frameSize.height * 0.4));
        [self addSubview:_placeholderIcon];
        [self addSubview:_appLabel];
    }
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
// Pictures can look alike, so every tile has its name at the bottom, on a shade that
// keeps it readable
- (void) addNameOverPicture {
    CGSize size = _appImage.frame.size;
    CGFloat height = size.height * 0.42;
    _nameShade = [[UIView alloc] initWithFrame:CGRectMake(0, size.height - height, size.width, height)];
    _nameShade.userInteractionEnabled = NO;
    CAGradientLayer* shade = [CAGradientLayer layer];
    shade.frame = _nameShade.bounds;
    shade.colors = @[(id)[UIColor clearColor].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.55].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.85].CGColor];
    shade.locations = @[@0, @0.45, @1];
    [_nameShade.layer addSublayer:shade];

    UILabel* name = [[UILabel alloc] init];
    name.text = _app.name;
    name.textColor = [UIColor whiteColor];
    name.font = MLRoundedFont(15, UIFontWeightSemibold);
    name.textAlignment = NSTextAlignmentCenter;
    name.numberOfLines = 2;
    name.lineBreakMode = NSLineBreakByTruncatingTail;
    CGFloat padding = 8;
    CGSize fit = [name sizeThatFits:CGSizeMake(size.width - 2 * padding, CGFLOAT_MAX)];
    CGFloat nameHeight = MIN(fit.height, height - padding);
    name.frame = CGRectMake(padding, height - padding - nameHeight, size.width - 2 * padding, nameHeight);
    [_nameShade addSubview:name];
    [self addSubview:_nameShade];
}

- (UIView*) makeRunningBadge {
    UILabel* label = [[UILabel alloc] init];
    label.text = @"RUNNING";
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightHeavy];
    label.textColor = [UIColor whiteColor];
    [label sizeToFit];

    UIImageView* icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]]];
    icon.tintColor = [UIColor whiteColor];
    [icon sizeToFit];

    CGFloat height = 26;
    CGFloat width = 10 + icon.bounds.size.width + 5 + label.bounds.size.width + 12;
    UIView* pill = [[UIView alloc] initWithFrame:CGRectMake(10, 10, width, height)];
    pill.backgroundColor = MLAccentColor();
    pill.layer.cornerRadius = height / 2;
    pill.userInteractionEnabled = NO;
    pill.layer.shadowColor = [UIColor blackColor].CGColor;
    pill.layer.shadowOpacity = 0.4;
    pill.layer.shadowRadius = 6;
    pill.layer.shadowOffset = CGSizeMake(0, 2);

    icon.center = CGPointMake(10 + icon.bounds.size.width / 2, height / 2);
    label.center = CGPointMake(10 + icon.bounds.size.width + 5 + label.bounds.size.width / 2, height / 2);
    [pill addSubview:icon];
    [pill addSubview:label];
    return pill;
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
    
#if !TARGET_OS_TV
    // Show no shadow for hidden apps. Because we adjust the opacity of the
    // cells for hidden apps, it makes them look bad when the shadow draws
    // through the app tile.
    self.superview.layer.shadowOpacity = _app.hidden ? 0.0f : 0.45f;
#endif
    
    // Update opacity if neccessary
    [self setAlpha:_app.hidden ? 0.4 : 1.0];
    
    // Queue the next refresh cycle
    [self performSelector:@selector(updateLoop) withObject:self afterDelay:REFRESH_CYCLE];
}

@end
