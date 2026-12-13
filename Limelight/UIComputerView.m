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

@implementation UIComputerView {
    TemporaryHost* _host;
    id<HostCallback> _callback;
    BOOL _isAddCard;
    UIView* _iconContainer;
    CAGradientLayer* _iconGradient;
    UIImageView* _iconView;
    UIView* _badgeView;
    UIImageView* _badgeIcon;
    UILabel* _nameLabel;
    UIView* _statusDot;
    UILabel* _statusLabel;
    UIActivityIndicatorView* _statusSpinner;
    CAShapeLayer* _dashedBorder;
}
static const float REFRESH_CYCLE = 2.0f;

+ (CGSize) cardSize {
    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        return CGSizeMake(200, 212);
    }
    return CGSizeMake(158, 176);
}

- (id) init {
    self = [super init];
    CGSize size = [UIComputerView cardSize];
    self.frame = CGRectMake(0, 0, size.width, size.height);

    self.backgroundColor = MLCardColor();
    self.layer.cornerRadius = 24.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 1.0;
    self.layer.borderColor = MLBorderColor().CGColor;
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOffset = CGSizeMake(0, 10);
    self.layer.shadowRadius = 18.0;
    self.layer.shadowOpacity = 0.35;
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:24.0].CGPath;

    CGFloat iconSize = size.width >= 200 ? 76 : 64;
    _iconContainer = [[UIView alloc] initWithFrame:CGRectMake((size.width - iconSize) / 2, 22, iconSize, iconSize)];
    _iconContainer.userInteractionEnabled = NO;
    _iconContainer.layer.cornerRadius = iconSize / 2;
    _iconContainer.layer.masksToBounds = YES;
    _iconGradient = MLMakeAccentGradient();
    _iconGradient.frame = _iconContainer.bounds;
    [_iconContainer.layer addSublayer:_iconGradient];

    _iconView = [[UIImageView alloc] initWithFrame:_iconContainer.bounds];
    _iconView.contentMode = UIViewContentModeCenter;
    _iconView.tintColor = [UIColor whiteColor];
    [_iconContainer addSubview:_iconView];

    CGFloat badgeSize = 26;
    _badgeView = [[UIView alloc] initWithFrame:CGRectMake(CGRectGetMaxX(_iconContainer.frame) - badgeSize + 4, CGRectGetMaxY(_iconContainer.frame) - badgeSize + 4, badgeSize, badgeSize)];
    _badgeView.userInteractionEnabled = NO;
    _badgeView.layer.cornerRadius = badgeSize / 2;
    _badgeView.layer.borderWidth = 3.0;
    _badgeView.layer.borderColor = MLCardColor().CGColor;
    _badgeView.hidden = YES;
    _badgeIcon = [[UIImageView alloc] initWithFrame:_badgeView.bounds];
    _badgeIcon.contentMode = UIViewContentModeCenter;
    _badgeIcon.tintColor = [UIColor whiteColor];
    [_badgeView addSubview:_badgeIcon];

    _nameLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, CGRectGetMaxY(_iconContainer.frame) + 16, size.width - 24, 22)];
    _nameLabel.font = MLRoundedFont(17, UIFontWeightSemibold);
    _nameLabel.textColor = MLTextColor();
    _nameLabel.textAlignment = NSTextAlignmentCenter;
    _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _nameLabel.adjustsFontSizeToFitWidth = YES;
    _nameLabel.minimumScaleFactor = 0.8;

    _statusLabel = [[UILabel alloc] init];
    _statusLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    _statusLabel.textColor = MLMutedTextColor();

    _statusDot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 8)];
    _statusDot.layer.cornerRadius = 4;
    _statusDot.userInteractionEnabled = NO;

    _statusSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _statusSpinner.color = MLMutedTextColor();
    _statusSpinner.hidesWhenStopped = YES;
    _statusSpinner.transform = CGAffineTransformMakeScale(0.7, 0.7);
    _statusSpinner.userInteractionEnabled = NO;

    for (UIView* v in @[_iconContainer, _badgeView, _nameLabel, _statusLabel, _statusDot, _statusSpinner]) {
        v.userInteractionEnabled = NO;
        [self addSubview:v];
    }

    [self addTarget:self action:@selector(hostButtonSelected:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [self addTarget:self action:@selector(hostButtonDeselected:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];

    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;

    // Allow the button style to change when moused over
    self.pointerInteractionEnabled = YES;
    self.focusEffect = [UIFocusHaloEffect effectWithRoundedRect:CGRectInset(self.bounds, -6.0, -6.0)
                                                  cornerRadius:28.0
                                                         curve:kCACornerCurveContinuous];
    return self;
}

- (void) hostButtonSelected:(id)sender {
    MLAnimatePress(self, YES);
}

- (void) hostButtonDeselected:(id)sender {
    MLAnimatePress(self, NO);
}

- (void) setSymbol:(NSString*)name pointSize:(CGFloat)pointSize onImageView:(UIImageView*)imageView {
    UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightSemibold];
    imageView.image = [UIImage systemImageNamed:name withConfiguration:config];
}

- (void) layoutStatusRow {
    [_statusLabel sizeToFit];
    BOOL spinning = _statusSpinner.isAnimating;
    CGFloat leadWidth = spinning ? 16 : (_statusDot.hidden ? 0 : 8);
    CGFloat gap = leadWidth > 0 ? 6 : 0;
    CGFloat maxLabelWidth = self.bounds.size.width - 24 - leadWidth - gap;
    CGFloat labelWidth = MIN(_statusLabel.bounds.size.width, maxLabelWidth);
    CGFloat total = leadWidth + gap + labelWidth;
    CGFloat x = (self.bounds.size.width - total) / 2;
    CGFloat y = CGRectGetMaxY(_nameLabel.frame) + 8;
    CGFloat rowHeight = 18;

    _statusDot.center = CGPointMake(x + 4, y + rowHeight / 2);
    _statusSpinner.center = CGPointMake(x + 8, y + rowHeight / 2);
    _statusLabel.frame = CGRectMake(x + leadWidth + gap, y, labelWidth, rowHeight);
}

- (void) setStatus:(NSString*)text color:(UIColor*)color spinning:(BOOL)spinning {
    _statusLabel.text = text;
    if (spinning) {
        _statusDot.hidden = YES;
        [_statusSpinner startAnimating];
    }
    else {
        [_statusSpinner stopAnimating];
        _statusDot.hidden = (color == nil);
        _statusDot.backgroundColor = color;
    }
    [self layoutStatusRow];
}

- (void) setBadge:(NSString*)symbol color:(UIColor*)color {
    if (symbol == nil) {
        _badgeView.hidden = YES;
        return;
    }
    _badgeView.hidden = NO;
    _badgeView.backgroundColor = color;
    [self setSymbol:symbol pointSize:11 onImageView:_badgeIcon];
}

- (id) initForAddWithCallback:(id<HostCallback>)callback {
    self = [self init];
    _callback = callback;
    _isAddCard = YES;

    [self addTarget:self action:@selector(addClicked) forControlEvents:UIControlEventPrimaryActionTriggered];

    self.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.03];
    self.layer.borderWidth = 0;
    self.layer.shadowOpacity = 0;

    _dashedBorder = [CAShapeLayer layer];
    _dashedBorder.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 1, 1) cornerRadius:23.0].CGPath;
    _dashedBorder.fillColor = [UIColor clearColor].CGColor;
    _dashedBorder.strokeColor = [MLTintColor() colorWithAlphaComponent:0.45].CGColor;
    _dashedBorder.lineWidth = 1.5;
    _dashedBorder.lineDashPattern = @[@6, @5];
    [self.layer addSublayer:_dashedBorder];

    _iconGradient.hidden = YES;
    _iconContainer.backgroundColor = [MLTintColor() colorWithAlphaComponent:0.14];
    _iconView.tintColor = MLTintColor();
    [self setSymbol:@"plus" pointSize:26 onImageView:_iconView];

    _nameLabel.text = @"Add PC";
    [self setStatus:@"Enter an IP address" color:nil spinning:NO];

    self.accessibilityLabel = @"Add PC manually";
    self.accessibilityHint = @"Enter the address of a PC to stream from";
    return self;
}

- (id) initWithComputer:(TemporaryHost*)host andCallback:(id<HostCallback>)callback {
    self = [self init];
    _host = host;
    _callback = callback;

    UIContextMenuInteraction* rightClickInteraction = [[UIContextMenuInteraction alloc] initWithDelegate:self];
    [self addInteraction:rightClickInteraction];

    [self addTarget:self action:@selector(hostClicked) forControlEvents:UIControlEventPrimaryActionTriggered];

    [self setSymbol:@"desktopcomputer" pointSize:28 onImageView:_iconView];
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
    if (host.state == StateOnline) {
        _iconContainer.alpha = 1.0;
        if (host.pairState == PairStateUnpaired) {
            status = @"Tap to pair";
            [self setStatus:status color:MLWarningColor() spinning:NO];
            [self setBadge:@"lock.fill" color:MLWarningColor()];
        }
        else if (host.currentGame != nil && host.currentGame.length > 0 && ![host.currentGame isEqualToString:@"0"]) {
            status = @"In game";
            [self setStatus:status color:MLAccentColor() spinning:NO];
            [self setBadge:@"play.fill" color:MLAccentColor()];
        }
        else {
            status = @"Online";
            [self setStatus:status color:MLOnlineColor() spinning:NO];
            [self setBadge:nil color:nil];
        }
    }
    else if (host.state == StateOffline) {
        _iconContainer.alpha = 0.55;
        status = @"Offline";
        [self setStatus:status color:MLErrorColor() spinning:NO];
        [self setBadge:@"wifi.slash" color:MLCardRaisedColor()];
    }
    else {
        _iconContainer.alpha = 0.85;
        status = @"Checking…";
        [self setStatus:status color:nil spinning:YES];
        [self setBadge:nil color:nil];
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
