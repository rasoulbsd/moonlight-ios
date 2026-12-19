//
//  UIComputerView.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/22/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "UIComputerView.h"

#if TARGET_OS_TV

@implementation UIComputerView {
    TemporaryHost* _host;
    UIImageView* _hostIcon;
    UILabel* _hostLabel;
    UIImageView* _hostOverlay;
    UIActivityIndicatorView* _hostSpinner;
    id<HostCallback> _callback;
    CGSize _labelSize;
}
static const float REFRESH_CYCLE = 2.0f;

#if TARGET_OS_TV
static const int ITEM_PADDING = 50;
static const int LABEL_DY = 40;
#else
static const int ITEM_PADDING = 0;
static const int LABEL_DY = 20;
#endif

- (id) init {
    self = [super init];
        
#if TARGET_OS_TV
    self.frame = CGRectMake(0, 0, 400, 400);
#else
    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        self.frame = CGRectMake(0, 0, 200, 200);
    } else {
        self.frame = CGRectMake(0, 0, 100, 100);
    }
#endif
    
    _hostIcon = [[UIImageView alloc] initWithFrame:self.frame];
    [_hostIcon setImage:[UIImage imageNamed:@"Computer"]];
    
    self.layer.shadowColor = [[UIColor blackColor] CGColor];
    self.layer.shadowOffset = CGSizeMake(5,8);
    self.layer.shadowOpacity = 0.3;

    [self addTarget:self action:@selector(hostButtonSelected:) forControlEvents:UIControlEventTouchDown];
    [self addTarget:self action:@selector(hostButtonDeselected:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    
    _hostLabel = [[UILabel alloc] init];
    _hostLabel.textColor = [UIColor whiteColor];
    
    _hostOverlay = [[UIImageView alloc] initWithFrame:CGRectMake(self.frame.size.width / 3, _hostIcon.frame.size.height / 4, _hostIcon.frame.size.width / 3, self.frame.size.height / 3)];
    _hostSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _hostSpinner.color = [UIColor whiteColor];
    [_hostSpinner setFrame:_hostOverlay.frame];
    _hostSpinner.userInteractionEnabled = NO;
    _hostSpinner.hidesWhenStopped = YES;

    [self addSubview:_hostLabel];
    [self addSubview:_hostIcon];
    
#if TARGET_OS_TV
    _hostIcon.clipsToBounds = NO;
    _hostIcon.adjustsImageWhenAncestorFocused = YES;
    _hostIcon.masksFocusEffectToContents = YES;
    
    _hostOverlay.masksFocusEffectToContents = YES;
    _hostOverlay.adjustsImageWhenAncestorFocused = NO;
    
    [_hostIcon.overlayContentView addSubview:_hostOverlay];
    [_hostIcon.overlayContentView addSubview:_hostSpinner];
#else
    [self addSubview:_hostOverlay];
    [self addSubview:_hostSpinner];
    
    // Allow the button style to change when moused over
    self.pointerInteractionEnabled = YES;
#endif
    
    return self;
}

- (void) hostButtonSelected:(id)sender {
    _hostIcon.layer.opacity = 0.5f;
    _hostSpinner.layer.opacity = 0.5f;
    _hostOverlay.layer.opacity = 0.5f;
}
- (void) hostButtonDeselected:(id)sender {
    _hostIcon.layer.opacity = 1.0f;
    _hostSpinner.layer.opacity = 1.0f;
    _hostOverlay.layer.opacity = 1.0f;
}

- (id) initForAddWithCallback:(id<HostCallback>)callback {
    self = [self init];
    _callback = callback;
    
    [self addTarget:self action:@selector(addClicked) forControlEvents:UIControlEventPrimaryActionTriggered];
    
    [_hostLabel setText:@"Add Host Manually"];
    [_hostLabel sizeToFit];
    
    [_hostOverlay setImage:[UIImage imageNamed:@"AddOverlayIcon"]];
    
    [self updateBounds];
        
    return self;
}

- (id) initWithComputer:(TemporaryHost*)host andCallback:(id<HostCallback>)callback {
    self = [self init];
    _host = host;
    _callback = callback;
    
    // Use UIContextMenuInteraction on iOS and a standard UILongPressGestureRecognizer
    // on tvOS.
#if !TARGET_OS_TV
    UIContextMenuInteraction* rightClickInteraction = [[UIContextMenuInteraction alloc] initWithDelegate:self];
    [self addInteraction:rightClickInteraction];
#else
    UILongPressGestureRecognizer* longPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hostLongClicked:)];
    [self addGestureRecognizer:longPressRecognizer];
#endif
    
    [self addTarget:self action:@selector(hostClicked) forControlEvents:UIControlEventPrimaryActionTriggered];
    
    [self updateContentsForHost:host];

    return self;
}

- (void)didMoveToSuperview {
    // Start our update loop when we are added to our cell
    if (self.superview != nil && _host != nil) {
        [self updateLoop];
    }
}

- (void) updateBounds {
    float x = FLT_MAX;
    float y = FLT_MAX;
    float width = 0;
    float height;
    
    float iconX = _hostIcon.frame.origin.x + _hostIcon.frame.size.width / 2;
    _hostLabel.center = CGPointMake(iconX, _hostIcon.frame.origin.y + _hostIcon.frame.size.height + LABEL_DY);
    
    x = MIN(x, _hostIcon.frame.origin.x);
    x = MIN(x, _hostLabel.frame.origin.x);
    
    y = MIN(y, _hostIcon.frame.origin.y);
    y = MIN(y, _hostLabel.frame.origin.y);

    width = MAX(width, _hostIcon.frame.size.width);
    width = MAX(width, _hostLabel.frame.size.width);
    
    height = _hostIcon.frame.size.height +
        _hostLabel.frame.size.height +
        LABEL_DY / 2;
    
    self.bounds = CGRectMake(x - ITEM_PADDING, y - ITEM_PADDING, width + 2 * ITEM_PADDING, height + 2 * ITEM_PADDING);
#if !TARGET_OS_TV
    self.focusEffect = [UIFocusHaloEffect effectWithRoundedRect:CGRectInset(self.bounds, -8.0, -8.0)
                                                  cornerRadius:16.0
                                                         curve:kCACornerCurveContinuous];
#endif
}

- (void) updateContentsForHost:(TemporaryHost*)host {
    _hostLabel.text = _host.name;
    [_hostLabel sizeToFit];
    
    if (host.state == StateOnline) {
        [_hostSpinner stopAnimating];

        if (host.pairState == PairStateUnpaired) {
            [_hostOverlay setImage:[UIImage imageNamed:@"LockedOverlayIcon"]];
        }
        else {
            [_hostOverlay setImage:nil];
        }
    }
    else if (host.state == StateOffline) {
        [_hostSpinner stopAnimating];
        [_hostOverlay setImage:[UIImage imageNamed:@"ErrorOverlayIcon"]];
    }
    else {
        [_hostSpinner startAnimating];
    }
    
    [self updateBounds];
}

- (void) updateLoop {
    // Stop immediately if the view has been detached
    if (self.superview == nil) {
        return;
    }
    
    [self updateContentsForHost:_host];
    
    // Queue the next refresh cycle
    [self performSelector:@selector(updateLoop) withObject:self afterDelay:REFRESH_CYCLE];
}

- (void) hostLongClicked:(UILongPressGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [_callback hostLongClicked:_host view:self];
    }
}

#if !TARGET_OS_TV
- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location {
    // We don't want to trigger the primary action at this point, so cancel
    // tracking touch on this view now. This will also have the (intended)
    // effect of removing the touch highlight on this view.
    [self cancelTrackingWithEvent:nil];
    
    [_callback hostLongClicked:_host view:self];
    return nil;
}
#endif

- (void) hostClicked {
    [_callback hostClicked:_host view:self];
}

- (void) addClicked {
    [_callback addHostClicked];
}

@end

#else

#import "Utility/MLTheme.h"

// The drawing's own coordinates; the view scales them
static const CGFloat SCENE_WIDTH = 240, SCENE_HEIGHT = 164;
static const CGFloat SUN_RADIUS = 19, HORIZON = 92;

@implementation MLPCSceneView {
    CALayer* _sun;
    NSArray<CALayer*>* _day;
}

- (instancetype) initWithWidth:(CGFloat)width {
    CGFloat scale = width / SCENE_WIDTH;
    self = [super initWithFrame:CGRectMake(0, 0, width, SCENE_HEIGHT * scale)];
    self.userInteractionEnabled = NO;

    CALayer* scene = [CALayer layer];
    scene.anchorPoint = CGPointZero;
    scene.bounds = CGRectMake(0, 0, SCENE_WIDTH, SCENE_HEIGHT);
    scene.position = CGPointZero;
    scene.affineTransform = CGAffineTransformMakeScale(scale, scale);
    [self.layer addSublayer:scene];

    // Stand and frame
    UIBezierPath* neck = [UIBezierPath bezierPath];
    [neck moveToPoint:CGPointMake(106, 136)];
    [neck addLineToPoint:CGPointMake(134, 136)];
    [neck addLineToPoint:CGPointMake(137, 154)];
    [neck addLineToPoint:CGPointMake(103, 154)];
    [neck closePath];
    [scene addSublayer:[self shape:neck fill:MLColorHex(0x2B2B2E, 1) scale:scale]];
    [scene addSublayer:[self shape:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(80, 152, 80, 6) cornerRadius:3] fill:MLColorHex(0x38383C, 1) scale:scale]];
    CAShapeLayer* frame = [self shape:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.5, 0.5, 239, 137) cornerRadius:10.5] fill:MLColorHex(0x0B0B0C, 1) scale:scale];
    frame.strokeColor = MLColorHex(0x3A3A3E, 1).CGColor;
    frame.lineWidth = 1;
    [scene addSublayer:frame];

    CALayer* screen = [CALayer layer];
    screen.frame = CGRectMake(6, 6, 228, 126);
    screen.cornerRadius = 5;
    screen.masksToBounds = YES;
    [scene addSublayer:screen];

    // Sky: the day fades in over the night
    CGFloat horizon = HORIZON - 6;
    CALayer* sky = [CALayer layer];
    sky.frame = CGRectMake(0, 0, 228, horizon);
    sky.masksToBounds = YES;
    [screen addSublayer:sky];
    CAGradientLayer* night = [CAGradientLayer layer];
    night.frame = sky.bounds;
    night.colors = @[(id)MLColorHex(0x141518, 1).CGColor, (id)MLColorHex(0x26282D, 1).CGColor];
    [sky addSublayer:night];
    CAGradientLayer* day = [CAGradientLayer layer];
    day.frame = sky.bounds;
    day.colors = @[(id)MLColorHex(0x2E3440, 1).CGColor, (id)MLColorHex(0x71504F, 1).CGColor, (id)MLColorHex(0xCF7A42, 1).CGColor, (id)MLColorHex(0xEDA552, 1).CGColor];
    day.locations = @[@0, @0.45, @0.8, @1];
    [sky addSublayer:day];

    _sun = [CALayer layer];
    _sun.bounds = CGRectMake(0, 0, 2 * SUN_RADIUS, 2 * SUN_RADIUS);
    _sun.cornerRadius = SUN_RADIUS;
    _sun.backgroundColor = MLColorHex(0xFFD596, 1).CGColor;
    [sky addSublayer:_sun];

    // Water, with the sun's reflection
    CALayer* water = [CALayer layer];
    water.frame = CGRectMake(0, horizon, 228, 126 - horizon);
    water.backgroundColor = MLColorHex(0x17171A, 1).CGColor;
    [screen addSublayer:water];
    CALayer* dayWater = [CALayer layer];
    dayWater.frame = water.bounds;
    dayWater.backgroundColor = MLColorHex(0x33251F, 1).CGColor;
    [water addSublayer:dayWater];
    const CGFloat lines[][3] = { { 122, 6, 48 }, { 130, 13, 32 }, { 126, 20, 30 }, { 138, 27, 18 }, { 142, 34, 10 } };
    UIBezierPath* reflection = [UIBezierPath bezierPath];
    for (int i = 0; i < 5; i++) {
        [reflection moveToPoint:CGPointMake(lines[i][0], lines[i][1])];
        [reflection addLineToPoint:CGPointMake(lines[i][0] + lines[i][2], lines[i][1])];
    }
    CAShapeLayer* reflectionLayer = [self shape:reflection fill:UIColor.clearColor scale:scale];
    reflectionLayer.strokeColor = MLColorHex(0xEDA552, 1).CGColor;
    reflectionLayer.lineWidth = 2;
    reflectionLayer.lineCap = kCALineCapRound;
    [dayWater addSublayer:reflectionLayer];

    CALayer* line = [CALayer layer];
    line.frame = CGRectMake(0, horizon - 0.5, 228, 1);
    line.backgroundColor = MLColorHex(0xEDEDED, 0.35).CGColor;
    [screen addSublayer:line];

    _day = @[day, dayWater];
    [self setSun:MLSunOnLine animated:NO];
    return self;
}

- (CAShapeLayer*) shape:(UIBezierPath*)path fill:(UIColor*)fill scale:(CGFloat)scale {
    CAShapeLayer* layer = [CAShapeLayer layer];
    layer.path = path.CGPath;
    layer.fillColor = fill.CGColor;
    // Stay sharp when the drawing is scaled up
    layer.contentsScale = 3 * MAX(1, scale);
    return layer;
}

- (void) setSun:(MLSunPosition)position animated:(BOOL)animated {
    const CGFloat heights[] = { -22, 0, 30, 52 };
    const float days[] = { 0, 0.45, 1, 1 };
    [CATransaction begin];
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [CATransaction setAnimationDuration:0.5];
        [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithControlPoints:0.22 :1 :0.36 :1]];
    }
    else {
        [CATransaction setDisableActions:YES];
    }
    _sun.position = CGPointMake(146, HORIZON - 6 - heights[position]);
    for (CALayer* layer in _day) {
        layer.opacity = days[position];
    }
    [CATransaction commit];
}

@end

@implementation UIComputerView {
    TemporaryHost* _host;
    id<HostCallback> _callback;
    MLPCSceneView* _scene;
    MLSunPosition _sun;
    UILabel* _nameLabel;
    UILabel* _statusLabel;
}
static const float REFRESH_CYCLE = 2.0f;
static const CGFloat CARD_RADIUS = 16;

+ (CGFloat) cardPadding {
    return [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? 20 : 16;
}

// Sized so that a whole card fits under the navigation bar on a phone in landscape
+ (CGSize) cardSize {
    CGFloat width = [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? 320 : 264;
    CGFloat padding = [self cardPadding];
    CGFloat scene = ceil((width - 2 * padding) * SCENE_HEIGHT / SCENE_WIDTH);
    return CGSizeMake(width, padding + scene + 16 + 24 + 4 + 20 + padding);
}

- (id) initWithCardFrame:(CGRect)frame {
    self = [super init];
    self.frame = frame;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 1.0;
    self.layer.borderColor = MLBorderColor().CGColor;

    [self addTarget:self action:@selector(hostButtonSelected:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [self addTarget:self action:@selector(hostButtonDeselected:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];

    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;

    // Allow the button style to change when moused over
    self.pointerInteractionEnabled = YES;
    return self;
}

- (void) setRadius:(CGFloat)radius {
    self.layer.cornerRadius = radius;
    self.focusEffect = [UIFocusHaloEffect effectWithRoundedRect:CGRectInset(self.bounds, -4.0, -4.0)
                                                  cornerRadius:radius + 4
                                                         curve:kCACornerCurveContinuous];
}

- (UILabel*) labelWithFont:(UIFont*)font color:(UIColor*)color {
    UILabel* label = [[UILabel alloc] init];
    label.font = font;
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.userInteractionEnabled = NO;
    [self addSubview:label];
    return label;
}

- (void) hostButtonSelected:(id)sender {
    MLAnimatePress(self, YES);
}

- (void) hostButtonDeselected:(id)sender {
    MLAnimatePress(self, NO);
}

// Adding a PC is rare, so it is a small button and not another card
- (id) initForAddWithCallback:(id<HostCallback>)callback {
    self = [self initWithCardFrame:CGRectMake(0, 0, 116, 44)];
    _callback = callback;
    [self setRadius:10];

    UIImageView* icon = [[UIImageView alloc] initWithFrame:CGRectMake(12, 12, 20, 20)];
    icon.contentMode = UIViewContentModeCenter;
    icon.tintColor = MLSecondaryTextColor();
    icon.image = [UIImage systemImageNamed:@"plus" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightRegular]];
    icon.userInteractionEnabled = NO;
    [self addSubview:icon];

    _nameLabel = [self labelWithFont:[UIFont systemFontOfSize:15 weight:UIFontWeightMedium] color:MLSecondaryTextColor()];
    _nameLabel.text = @"Add PC";
    _nameLabel.frame = CGRectMake(40, 12, 68, 20);

    [self addTarget:self action:@selector(addClicked) forControlEvents:UIControlEventPrimaryActionTriggered];
    self.accessibilityLabel = @"Add PC";
    self.accessibilityHint = @"Enter the address of a PC to stream from";
    return self;
}

- (id) initWithComputer:(TemporaryHost*)host andCallback:(id<HostCallback>)callback {
    CGSize size = [UIComputerView cardSize];
    CGFloat padding = [UIComputerView cardPadding];
    self = [self initWithCardFrame:(CGRect){ CGPointZero, size }];
    _host = host;
    _callback = callback;
    self.backgroundColor = MLCardColor();
    [self setRadius:CARD_RADIUS];

    _scene = [[MLPCSceneView alloc] initWithWidth:size.width - 2 * padding];
    _scene.frame = (CGRect){ CGPointMake(padding, padding), _scene.bounds.size };
    _sun = MLSunOnLine;
    [self addSubview:_scene];

    CGFloat y = padding + ceil(_scene.bounds.size.height) + 16;
    _nameLabel = [self labelWithFont:[UIFont systemFontOfSize:18 weight:UIFontWeightMedium] color:MLTextColor()];
    _nameLabel.frame = CGRectMake(padding, y, size.width - 2 * padding, 24);
    _statusLabel = [self labelWithFont:[UIFont systemFontOfSize:14] color:MLSecondaryTextColor()];
    _statusLabel.frame = CGRectMake(padding, y + 28, size.width - 2 * padding, 20);

    UIContextMenuInteraction* rightClickInteraction = [[UIContextMenuInteraction alloc] initWithDelegate:self];
    [self addInteraction:rightClickInteraction];
    [self addTarget:self action:@selector(hostClicked) forControlEvents:UIControlEventPrimaryActionTriggered];

    [self updateContentsForHost:host];

    self.accessibilityHint = @"Shows the games on this PC. Touch and hold for more options.";
    return self;
}

- (void)didMoveToSuperview {
    // Start our update loop when we are added to our cell
    if (self.superview != nil && _host != nil) {
        [self updateLoop];
    }
}

- (void) updateContentsForHost:(TemporaryHost*)host {
    _nameLabel.text = _host.name;

    NSString* status;
    UIColor* color = MLSecondaryTextColor();
    MLSunPosition sun;
    if (host.state == StateOnline) {
        if (host.pairState == PairStateUnpaired) {
            status = @"Tap to pair";
            color = MLAccentColor();
            sun = MLSunOnLine;
        }
        else if (host.currentGame != nil && host.currentGame.length > 0 && ![host.currentGame isEqualToString:@"0"]) {
            status = @"Running an app";
            sun = MLSunHigh;
        }
        else {
            status = @"Online";
            sun = MLSunUp;
        }
    }
    else if (host.state == StateOffline) {
        status = @"Offline";
        color = MLMutedTextColor();
        sun = MLSunBelow;
    }
    else {
        status = @"Checking";
        color = MLMutedTextColor();
        sun = MLSunOnLine;
    }

    _statusLabel.text = status;
    _statusLabel.textColor = color;
    if (sun != _sun) {
        _sun = sun;
        // Cards are rebuilt often; only a card that is on screen shows the sun moving
        [_scene setSun:sun animated:self.window != nil];
    }
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", _host.name ?: @"PC", status];
}

- (void) updateLoop {
    // Stop immediately if the view has been detached
    if (self.superview == nil) {
        return;
    }

    [self updateContentsForHost:_host];

    // Queue the next refresh cycle
    [self performSelector:@selector(updateLoop) withObject:self afterDelay:REFRESH_CYCLE];
}

- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location {
    // We don't want to trigger the primary action at this point, so cancel
    // tracking touch on this view now. This will also have the (intended)
    // effect of removing the touch highlight on this view.
    [self cancelTrackingWithEvent:nil];
    MLAnimatePress(self, NO);
    MLHapticSelection();

    [_callback hostLongClicked:_host view:self];
    return nil;
}

- (void) hostClicked {
    MLHapticTap();
    [_callback hostClicked:_host view:self];
}

- (void) addClicked {
    MLHapticTap();
    [_callback addHostClicked];
}

@end

#endif
