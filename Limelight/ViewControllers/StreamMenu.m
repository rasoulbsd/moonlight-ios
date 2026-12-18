//
//  StreamMenu.m
//  Moonlight
//

#import "StreamMenu.h"

#if !TARGET_OS_TV

#import "../Utility/MLTheme.h"

static NSString* const kShowsButtonKey = @"ml.stream.menuButton";
static NSString* const kRemindsToLockKey = @"ml.stream.lockReminder";
static NSString* const kEdgeKey = @"ml.stream.menuEdge";
static NSString* const kOffsetKey = @"ml.stream.menuOffset";

static const CGFloat BUTTON_SIZE = 48;
static const CGFloat EDGE_MARGIN = 8;
static const CGFloat IDLE_ALPHA = 0.6;

typedef NS_ENUM(NSInteger, MLMenuEdge) {
    MLMenuEdgeLeft = 0,
    MLMenuEdgeRight,
    MLMenuEdgeTop,
    MLMenuEdgeBottom,
};

@implementation MLStreamMenuItem

+ (instancetype)itemWithTitle:(NSString*)title symbol:(NSString*)symbol handler:(void (^)(void))handler {
    MLStreamMenuItem* item = [[MLStreamMenuItem alloc] init];
    item->_title = title;
    item->_symbol = symbol;
    item->_handler = [handler copy];
    return item;
}

@end

@implementation MLStreamMenu {
    NSArray<MLStreamMenuItem*>* (^_itemsProvider)(void);
    UIButton* _button;
    UIVisualEffectView* _panel;
    MLMenuEdge _edge;
    CGFloat _offset;
    CGPoint _dragStartCenter;
    BOOL _dragging;
}

#pragma mark Preferences

+ (BOOL)boolForKey:(NSString*)key {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    return [defaults objectForKey:key] == nil ? YES : [defaults boolForKey:key];
}

+ (BOOL)showsButton { return [self boolForKey:kShowsButtonKey]; }
+ (void)setShowsButton:(BOOL)value { [[NSUserDefaults standardUserDefaults] setBool:value forKey:kShowsButtonKey]; }
+ (BOOL)remindsToLock { return [self boolForKey:kRemindsToLockKey]; }
+ (void)setRemindsToLock:(BOOL)value { [[NSUserDefaults standardUserDefaults] setBool:value forKey:kRemindsToLockKey]; }

#pragma mark Button

- (instancetype)initWithItems:(NSArray<MLStreamMenuItem*>* (^)(void))itemsProvider {
    self = [super initWithFrame:CGRectZero];
    _itemsProvider = [itemsProvider copy];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    BOOL saved = [defaults objectForKey:kEdgeKey] != nil;
    _edge = saved ? (MLMenuEdge)MAX(MLMenuEdgeLeft, MIN(MLMenuEdgeBottom, [defaults integerForKey:kEdgeKey])) : MLMenuEdgeRight;
    _offset = saved ? MAX(0.0, MIN(1.0, [defaults doubleForKey:kOffsetKey])) : 0.3;

    _button = [UIButton buttonWithType:UIButtonTypeCustom];
    _button.bounds = CGRectMake(0, 0, BUTTON_SIZE, BUTTON_SIZE);
    _button.layer.cornerRadius = BUTTON_SIZE / 2;
    _button.layer.borderWidth = 1;
    _button.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.22].CGColor;
    _button.layer.shadowColor = [UIColor blackColor].CGColor;
    _button.layer.shadowOpacity = 0.35;
    _button.layer.shadowRadius = 8;
    _button.layer.shadowOffset = CGSizeMake(0, 3);
    _button.backgroundColor = MLCardColor();
    _button.tintColor = MLTextColor();
    _button.alpha = IDLE_ALPHA;
    _button.accessibilityLabel = @"Stream menu";
    _button.pointerInteractionEnabled = YES;
    [self updateButtonIcon];
    [_button addTarget:self action:@selector(buttonTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_button];

    _dragRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(buttonDragged:)];
    _dragRecognizer.maximumNumberOfTouches = 1;
    [_button addGestureRecognizer:_dragRecognizer];
    return self;
}

- (void)updateButtonIcon {
    UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightSemibold];
    [_button setImage:[UIImage systemImageNamed:_panel != nil ? @"xmark" : @"slider.horizontal.3" withConfiguration:config] forState:UIControlStateNormal];
}

// Where the button's center may be
- (CGRect)centerArea {
    CGRect area = UIEdgeInsetsInsetRect(self.bounds, self.safeAreaInsets);
    area = CGRectInset(area, BUTTON_SIZE / 2 + EDGE_MARGIN, BUTTON_SIZE / 2 + EDGE_MARGIN);
    return CGRectIsNull(area) ? CGRectZero : area;
}

- (CGPoint)restingCenter {
    CGRect area = [self centerArea];
    CGFloat x = CGRectGetMinX(area) + _offset * area.size.width;
    CGFloat y = CGRectGetMinY(area) + _offset * area.size.height;
    switch (_edge) {
        case MLMenuEdgeLeft: return CGPointMake(CGRectGetMinX(area), y);
        case MLMenuEdgeRight: return CGPointMake(CGRectGetMaxX(area), y);
        case MLMenuEdgeTop: return CGPointMake(x, CGRectGetMinY(area));
        case MLMenuEdgeBottom: return CGPointMake(x, CGRectGetMaxY(area));
    }
    return CGPointZero;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_dragging) {
        _button.center = [self restingCenter];
    }
    [self layoutPanel];
}

- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self setNeedsLayout];
}

// Everything that isn't the button or the open panel belongs to the stream
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView* hit = [super hitTest:point withEvent:event];
    if (hit == self && _panel == nil) {
        return nil;
    }
    return hit;
}

- (void)buttonDragged:(UIPanGestureRecognizer*)gesture {
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
            [self closePanel];
            _dragging = YES;
            _dragStartCenter = _button.center;
            _button.alpha = 1.0;
            break;
        case UIGestureRecognizerStateChanged: {
            CGPoint translation = [gesture translationInView:self];
            CGRect area = [self centerArea];
            _button.center = CGPointMake(MAX(CGRectGetMinX(area), MIN(CGRectGetMaxX(area), _dragStartCenter.x + translation.x)),
                                         MAX(CGRectGetMinY(area), MIN(CGRectGetMaxY(area), _dragStartCenter.y + translation.y)));
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            if (_dragging) {
                _dragging = NO;
                [self snapToNearestEdge];
            }
            break;
        default:
            break;
    }
}

- (void)snapToNearestEdge {
    CGRect area = [self centerArea];
    CGPoint center = _button.center;
    CGFloat distances[] = {
        center.x - CGRectGetMinX(area), CGRectGetMaxX(area) - center.x,
        center.y - CGRectGetMinY(area), CGRectGetMaxY(area) - center.y,
    };
    _edge = MLMenuEdgeLeft;
    for (NSInteger edge = MLMenuEdgeRight; edge <= MLMenuEdgeBottom; edge++) {
        if (distances[edge] < distances[_edge]) {
            _edge = (MLMenuEdge)edge;
        }
    }
    BOOL vertical = _edge == MLMenuEdgeLeft || _edge == MLMenuEdgeRight;
    _offset = vertical ? (center.y - CGRectGetMinY(area)) / MAX(1.0, area.size.height)
                       : (center.x - CGRectGetMinX(area)) / MAX(1.0, area.size.width);

    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:_edge forKey:kEdgeKey];
    [defaults setDouble:_offset forKey:kOffsetKey];

    MLHapticTap();
    [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.35 delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self->_button.center = [self restingCenter];
        self->_button.alpha = IDLE_ALPHA;
    } completion:nil];
}

#pragma mark Panel

- (void)buttonTapped {
    MLHapticTap();
    if (_panel != nil) {
        [self closePanel];
    }
    else {
        [self openPanel];
    }
}

- (void)openPanel {
    _panel = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    _panel.contentView.backgroundColor = [MLBackgroundColor() colorWithAlphaComponent:0.45];
    _panel.layer.cornerRadius = 22;
    _panel.layer.cornerCurve = kCACornerCurveContinuous;
    _panel.layer.borderWidth = 1;
    _panel.layer.borderColor = MLBorderColor().CGColor;
    _panel.clipsToBounds = YES;
    _panel.accessibilityViewIsModal = YES;

    for (MLStreamMenuItem* item in _itemsProvider()) {
        [_panel.contentView addSubview:[self tileForItem:item]];
    }
    [self insertSubview:_panel belowSubview:_button];
    [self updateButtonIcon];
    _button.accessibilityLabel = @"Close stream menu";
    [self layoutPanel];

    _panel.alpha = 0;
    [UIView animateWithDuration:0.18 animations:^{
        self->_panel.alpha = 1;
        self->_button.alpha = 1;
    }];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _panel);
}

- (void)closePanel {
    if (_panel == nil) {
        return;
    }
    UIView* panel = _panel;
    _panel = nil;
    [self updateButtonIcon];
    _button.accessibilityLabel = @"Stream menu";
    [UIView animateWithDuration:0.15 animations:^{
        panel.alpha = 0;
        self->_button.alpha = IDLE_ALPHA;
    } completion:^(BOOL finished) {
        [panel removeFromSuperview];
    }];
}

- (UIButton*)tileForItem:(MLStreamMenuItem*)item {
    UIButtonConfiguration* config = [UIButtonConfiguration filledButtonConfiguration];
    config.image = [UIImage systemImageNamed:item.symbol];
    config.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightMedium];
    config.imagePlacement = NSDirectionalRectEdgeTop;
    config.imagePadding = 6;
    config.contentInsets = NSDirectionalEdgeInsetsMake(6, 2, 6, 2);
    config.attributedTitle = [[NSAttributedString alloc] initWithString:item.title attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightMedium] }];
    config.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    config.titleLineBreakMode = NSLineBreakByTruncatingTail;
    config.baseForegroundColor = item.destructive ? MLColorHex(0xFDA4AF, 1.0) : MLTextColor();
    config.baseBackgroundColor = item.destructive ? [MLAccentColor() colorWithAlphaComponent:0.22] : [MLCardRaisedColor() colorWithAlphaComponent:0.85];
    config.background.cornerRadius = 14;
    config.cornerStyle = UIButtonConfigurationCornerStyleFixed;

    __weak typeof(self) weakSelf = self;
    UIButton* tile = [UIButton buttonWithConfiguration:config primaryAction:[UIAction actionWithHandler:^(UIAction* action) {
        MLHapticTap();
        [weakSelf closePanel];
        item.handler();
    }]];
    tile.accessibilityLabel = item.title;
    return tile;
}

- (void)layoutPanel {
    if (_panel == nil) {
        return;
    }
    const CGFloat padding = 12, spacing = 8, tileWidth = 92, tileHeight = 66;
    CGRect area = CGRectInset(UIEdgeInsetsInsetRect(self.bounds, self.safeAreaInsets), EDGE_MARGIN, EDGE_MARGIN);
    NSArray<UIView*>* tiles = _panel.contentView.subviews;
    NSInteger count = tiles.count;

    // Three columns, or more when the screen is too short for that (a phone in landscape)
    CGFloat roomForTiles = area.size.height - 2 * padding + spacing;
    NSInteger maxRows = MAX(1, (NSInteger)floor(roomForTiles / (tileHeight + spacing)));
    NSInteger columns = MAX(3, (NSInteger)ceil((double)count / maxRows));
    NSInteger rows = (count + columns - 1) / columns;
    CGSize size = CGSizeMake(columns * tileWidth + (columns - 1) * spacing + 2 * padding,
                             rows * tileHeight + (rows - 1) * spacing + 2 * padding);
    for (NSInteger i = 0; i < count; i++) {
        tiles[i].frame = CGRectMake(padding + (i % columns) * (tileWidth + spacing),
                                    padding + (i / columns) * (tileHeight + spacing), tileWidth, tileHeight);
    }

    // Next to the button, on the inner side of its edge
    CGPoint button = [self restingCenter];
    CGFloat gap = BUTTON_SIZE / 2 + 10;
    CGPoint origin = CGPointMake(button.x - size.width / 2, button.y - size.height / 2);
    switch (_edge) {
        case MLMenuEdgeLeft: origin.x = button.x + gap; break;
        case MLMenuEdgeRight: origin.x = button.x - gap - size.width; break;
        case MLMenuEdgeTop: origin.y = button.y + gap; break;
        case MLMenuEdgeBottom: origin.y = button.y - gap - size.height; break;
    }
    origin.x = MAX(CGRectGetMinX(area), MIN(CGRectGetMaxX(area) - size.width, origin.x));
    origin.y = MAX(CGRectGetMinY(area), MIN(CGRectGetMaxY(area) - size.height, origin.y));
    _panel.frame = (CGRect){ origin, size };
}

// A touch next to the open panel closes it instead of reaching the stream
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self closePanel];
}

- (BOOL)accessibilityPerformEscape {
    if (_panel == nil) {
        return NO;
    }
    [self closePanel];
    return YES;
}

@end

#endif
