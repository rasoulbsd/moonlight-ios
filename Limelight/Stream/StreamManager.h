//
//  StreamManager.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/20/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "StreamConfiguration.h"
#import "Connection.h"
#import "VideoDecoderRenderer.h"

@interface StreamManager : NSOperation

- (id) initWithConfig:(StreamConfiguration*)config renderView:(UIView*)view connectionCallbacks:(id<ConnectionCallbacks>)callback;

- (void) stopStream;

// Exists once the host has started the stream. Only use it on the main thread.
@property (nonatomic, readonly) VideoDecoderRenderer* renderer;

- (NSString*) getStatsOverlayText;

@end
