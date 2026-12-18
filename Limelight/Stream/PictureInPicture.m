//
//  PictureInPicture.m
//  Moonlight
//

#import "PictureInPicture.h"

#if !TARGET_OS_TV

@import AVKit;

@implementation MLAppSwitching

static NSString* const kModeKey = @"ml.background.mode";
static NSString* const kMutesKey = @"ml.background.mutes";
static NSString* const kMinutesKey = @"ml.background.minutes";

+ (MLAppSwitchMode)mode {
    NSInteger mode = [[NSUserDefaults standardUserDefaults] integerForKey:kModeKey];
    return mode >= 0 && mode < MLAppSwitchModeCount ? (MLAppSwitchMode)mode : MLAppSwitchModeWindow;
}
+ (void)setMode:(MLAppSwitchMode)mode { [[NSUserDefaults standardUserDefaults] setInteger:mode forKey:kModeKey]; }
+ (BOOL)mutes { return [[NSUserDefaults standardUserDefaults] boolForKey:kMutesKey]; }
+ (void)setMutes:(BOOL)mutes { [[NSUserDefaults standardUserDefaults] setBool:mutes forKey:kMutesKey]; }
+ (NSInteger)minutes {
    NSNumber* minutes = [[NSUserDefaults standardUserDefaults] objectForKey:kMinutesKey];
    return minutes != nil ? MAX(0, minutes.integerValue) : 30;
}
+ (void)setMinutes:(NSInteger)minutes { [[NSUserDefaults standardUserDefaults] setInteger:minutes forKey:kMinutesKey]; }

+ (NSString*)nameForMode:(MLAppSwitchMode)mode {
    switch (mode) {
        case MLAppSwitchModeKeep: return @"Keep running";
        case MLAppSwitchModeEnd: return @"End the stream";
        default: return @"Small window";
    }
}

+ (NSString*)nameForMinutes:(NSInteger)minutes {
    return minutes == 0 ? @"Never" : minutes == 60 ? @"1 hour" : [NSString stringWithFormat:@"%ld minutes", (long)minutes];
}

@end

@interface MLPictureInPicture () <AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate>
@end

@implementation MLPictureInPicture {
    AVPictureInPictureController* _controller;
}

+ (BOOL)supported {
    return [AVPictureInPictureController isPictureInPictureSupported];
}

- (void)setLayer:(AVSampleBufferDisplayLayer*)layer {
    _layer = layer;
    if (layer == nil) {
        [_controller stopPictureInPicture];
        _controller = nil;
        return;
    }
    if (![MLPictureInPicture supported]) {
        return;
    }
    AVPictureInPictureControllerContentSource* source = [[AVPictureInPictureControllerContentSource alloc] initWithSampleBufferDisplayLayer:layer playbackDelegate:self];
    if (_controller == nil) {
        _controller = [[AVPictureInPictureController alloc] initWithContentSource:source];
        _controller.delegate = self;
        // It's live: no skipping back and forth
        _controller.requiresLinearPlayback = YES;
        _controller.canStartPictureInPictureAutomaticallyFromInline = _automatic;
    }
    else {
        _controller.contentSource = source;
    }
}

- (void)setAutomatic:(BOOL)automatic {
    _automatic = automatic;
    _controller.canStartPictureInPictureAutomaticallyFromInline = automatic;
}

- (void)start {
    Log(LOG_I, @"Picture in Picture requested, possible: %d", _controller.pictureInPicturePossible);
    [_controller startPictureInPicture];
}

- (void)stop {
    [_controller stopPictureInPicture];
}

- (void)setActive:(BOOL)active {
    if (active != _active) {
        _active = active;
        Log(LOG_I, @"Picture in Picture %@", active ? @"on" : @"off");
        if (_changed != nil) {
            _changed(active);
        }
    }
}

#pragma mark Window

- (void)pictureInPictureControllerWillStartPictureInPicture:(AVPictureInPictureController *)controller {
    [self setActive:YES];
}

- (void)pictureInPictureController:(AVPictureInPictureController *)controller failedToStartPictureInPictureWithError:(NSError *)error {
    Log(LOG_E, @"Picture in Picture failed: %@", error);
    [self setActive:NO];
}

- (void)pictureInPictureControllerDidStopPictureInPicture:(AVPictureInPictureController *)controller {
    [self setActive:NO];
}

- (void)pictureInPictureController:(AVPictureInPictureController *)controller restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:(void (^)(BOOL))completionHandler {
    // The stream's screen is still there
    completionHandler(YES);
}

#pragma mark Playback: always live, never paused

- (void)pictureInPictureController:(AVPictureInPictureController *)controller setPlaying:(BOOL)playing {
}

- (CMTimeRange)pictureInPictureControllerTimeRangeForPlayback:(AVPictureInPictureController *)controller {
    return CMTimeRangeMake(kCMTimeNegativeInfinity, kCMTimePositiveInfinity);
}

- (BOOL)pictureInPictureControllerIsPlaybackPaused:(AVPictureInPictureController *)controller {
    return NO;
}

- (void)pictureInPictureController:(AVPictureInPictureController *)controller didTransitionToRenderSize:(CMVideoDimensions)newRenderSize {
}

- (void)pictureInPictureController:(AVPictureInPictureController *)controller skipByInterval:(CMTime)skipInterval completionHandler:(void (^)(void))completionHandler {
    completionHandler();
}

@end

#endif
