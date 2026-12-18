//
//  PictureInPicture.h
//  Moonlight
//
//  Shows the stream in iOS's small floating window while other apps are used.
//

#import <UIKit/UIKit.h>

#if !TARGET_OS_TV

@import AVFoundation;

NS_ASSUME_NONNULL_BEGIN

// What the user wants to happen to the stream when they switch to another app
typedef NS_ENUM(NSInteger, MLAppSwitchMode) {
    MLAppSwitchModeWindow = 0,
    MLAppSwitchModeKeep,
    MLAppSwitchModeEnd,
    MLAppSwitchModeCount
};

@interface MLAppSwitching : NSObject
@property (class, nonatomic) MLAppSwitchMode mode;
@property (class, nonatomic) BOOL mutes;
// How long to keep a stream nobody sees, in minutes. 0 is without a limit.
@property (class, nonatomic) NSInteger minutes;
+ (NSString*)nameForMode:(MLAppSwitchMode)mode;
+ (NSString*)nameForMinutes:(NSInteger)minutes;
@end

@interface MLPictureInPicture : NSObject

+ (BOOL)supported;

// The layer the stream is drawn on. It can be replaced at any time.
@property (nonatomic, nullable) AVSampleBufferDisplayLayer* layer;
// Whether switching to another app opens the window by itself
@property (nonatomic) BOOL automatic;
// The window is open, or about to be
@property (nonatomic, readonly) BOOL active;
// Called on the main thread when active changes
@property (nonatomic, copy, nullable) void (^changed)(BOOL active);

- (void)start;
- (void)stop;

@end

NS_ASSUME_NONNULL_END

#endif
