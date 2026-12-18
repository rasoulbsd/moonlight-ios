//
//  StreamMenu.h
//  Moonlight
//
//  Floating round button over the stream that opens a small panel of actions.
//

#import <UIKit/UIKit.h>

#if !TARGET_OS_TV

NS_ASSUME_NONNULL_BEGIN

@interface MLStreamMenuItem : NSObject
+ (instancetype)itemWithTitle:(NSString*)title symbol:(NSString*)symbol handler:(void (^)(void))handler;
@property (nonatomic, readonly) NSString* title;
@property (nonatomic, readonly) NSString* symbol;
@property (nonatomic, readonly) void (^handler)(void);
// Drawn in the warning color (ends the stream)
@property (nonatomic) BOOL destructive;
@end

// Covers the whole stream, but only takes touches on the button and, while it's
// open, on the panel. The button can be dragged anywhere: it snaps to the nearest
// edge and stays there for the next stream.
@interface MLStreamMenu : UIView

// Called each time the panel opens, so titles can follow the current state
- (instancetype)initWithItems:(NSArray<MLStreamMenuItem*>* (^)(void))itemsProvider;

@property (nonatomic, readonly) UIPanGestureRecognizer* dragRecognizer;

// User preferences
@property (class, nonatomic) BOOL showsButton;
@property (class, nonatomic) BOOL remindsToLock;

@end

NS_ASSUME_NONNULL_END

#endif
