//
//  VideoDecoderRenderer.h
//  Moonlight
//
//  Created by Cameron Gutman on 10/18/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

@import AVFoundation;

#import "ConnectionCallbacks.h"
#import "PictureInPicture.h"

#include "Limelight.h"

// What happens with the video while another app is in front
typedef NS_ENUM(NSInteger, MLVideoOutput) {
    // Drawn on the screen
    MLVideoOutputScreen,
    // Drawn in the Picture in Picture window, in the background
    MLVideoOutputWindow,
    // Received and thrown away, to keep the connection without using the decoder,
    // which iOS doesn't allow in the background
    MLVideoOutputNone,
};

@interface VideoDecoderRenderer : NSObject

// Only use this on the main thread
@property (nonatomic) MLVideoOutput output;
#if !TARGET_OS_TV
@property (nonatomic, readonly) MLPictureInPicture* pictureInPicture;
#endif

- (id)initWithView:(UIView*)view callbacks:(id<ConnectionCallbacks>)callbacks useFramePacing:(BOOL)useFramePacing;

- (void)setupWithVideoFormat:(int)videoFormat width:(int)videoWidth height:(int)videoHeight frameRate:(int)frameRate;
- (void)start;
- (void)stop;
- (void)setHdrMode:(BOOL)enabled;

- (int)submitDecodeBuffer:(unsigned char *)data length:(int)length bufferType:(int)bufferType decodeUnit:(PDECODE_UNIT)du;

@end
