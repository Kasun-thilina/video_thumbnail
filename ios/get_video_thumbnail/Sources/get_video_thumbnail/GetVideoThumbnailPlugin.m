#import "./include/get_video_thumbnail/GetVideoThumbnailPlugin.h"
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>

#if __has_include("webp/decode.h") && __has_include("webp/encode.h") && __has_include("webp/demux.h") && __has_include("webp/mux.h")
#import "webp/decode.h"
#import "webp/encode.h"
#import "webp/demux.h"
#import "webp/mux.h"
#elif __has_include(<libwebp/decode.h>) && __has_include(<libwebp/encode.h>) && __has_include(<libwebp/demux.h>) && __has_include(<libwebp/mux.h>)
#import <libwebp/decode.h>
#import <libwebp/encode.h>
#import <libwebp/demux.h>
#import <libwebp/mux.h>
#endif

@implementation GetVideoThumbnailPlugin
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
    FlutterMethodChannel* channel = [FlutterMethodChannel
                                     methodChannelWithName:@"plugins.kasunthilina.dev/get_video_thumbnail"
                                     binaryMessenger:[registrar messenger]];
    GetVideoThumbnailPlugin* instance = [[GetVideoThumbnailPlugin alloc] init];
    [registrar addMethodCallDelegate:instance channel:channel];
}

- (void)handleMethodCall:(FlutterMethodCall*)call result:(FlutterResult)result {
    
    NSDictionary *_args = call.arguments;
    
    NSString *file = _args[@"video"];

    NSMutableDictionary * headers = _args[@"headers"];

    NSString *path = _args[@"path"];
    int format = [[_args objectForKey:@"format"] intValue];
    int maxh = [[_args objectForKey:@"maxh"] intValue];
    int maxw = [[_args objectForKey:@"maxw"] intValue];
    int timeMs = [[_args objectForKey:@"timeMs"] intValue];
    int quality = [[_args objectForKey:@"quality"] intValue];
    BOOL fast = [[_args objectForKey:@"fast"] boolValue];
    NSArray<NSNumber *> *timesMs = _args[@"timesMs"];
    _args = nil;
    bool isLocalFile = [file hasPrefix:@"file://"] || [file hasPrefix:@"/"];
    
    NSURL *url = [file hasPrefix:@"file://"] ? [NSURL fileURLWithPath:[file substringFromIndex:7]] :
      ( [file hasPrefix:@"/"] ? [NSURL fileURLWithPath:file] : [NSURL URLWithString:file] );
    
    if ([@"data" isEqualToString:call.method]) {

        dispatch_async(dispatch_get_global_queue( DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(void){
            //Background Thread
            NSError *error = nil;
            NSData *data = [GetVideoThumbnailPlugin generateThumbnail:url headers:headers format:format maxHeight:maxh maxWidth:maxw timeMs:timeMs quality:quality fast:fast error:&error];
            if( data != nil ) {
                result( data );
            } else {
                result( [GetVideoThumbnailPlugin thumbnailError:error] );
            }
        });
        
    } else if ([@"file" isEqualToString:call.method]) {
        if( [path isEqual:[NSNull null]] && !isLocalFile ) {
            path = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) lastObject];
        }
        
        dispatch_async(dispatch_get_global_queue( DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(void){
            //Background Thread
           
            NSError *error = nil;
            NSData *data = [GetVideoThumbnailPlugin generateThumbnail:url headers:headers format:format maxHeight:maxh maxWidth:maxw timeMs:timeMs quality:quality fast:fast error:&error];
            if( data == nil ) {
                result( [GetVideoThumbnailPlugin thumbnailError:error] );
                return;
            }
            NSString *ext = ( (format == 0 ) ? @"jpg" : ( format == 1 ) ? @"png" : @"webp" );
            NSURL *thumbnail = [[url URLByDeletingPathExtension] URLByAppendingPathExtension:ext];

            if(path && [path isKindOfClass:[NSString class]] && path.length>0) {
                // Videos can share a name, and a video can have thumbnails at several times.
                NSString *name = [[thumbnail lastPathComponent] stringByDeletingPathExtension];
                NSString *key = [NSString stringWithFormat:@"%@|%d", file, timeMs];
                NSString *lastPart = [NSString stringWithFormat:@"%@_%08x.%@", name, [GetVideoThumbnailPlugin hashOf:key], ext];
                thumbnail = [NSURL fileURLWithPath:path];
                if( ![[thumbnail pathExtension] isEqualToString:ext] ) {
                    thumbnail = [thumbnail URLByAppendingPathComponent:lastPart];
                }
            }
            
            if( [data writeToURL:thumbnail options:0 error:&error] != YES ) {
                if( error != nil ) {
                    result( [FlutterError errorWithCode:[NSString stringWithFormat:@"Error %ld", error.code]
                                                message:error.domain
                                                details:error.localizedDescription] );
                } else result( [FlutterError errorWithCode:@"IO Error" message:@"Failed to write data to file" details:nil] );
            } else {
                // Not absoluteString, which would percent-encode spaces and other characters.
                result([thumbnail path]);
            }
        });
        
    } else if ([@"frames" isEqualToString:call.method]) {
        dispatch_async(dispatch_get_global_queue( DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(void){
            AVAssetImageGenerator *generator = [GetVideoThumbnailPlugin generatorForURL:url headers:headers maxHeight:maxh maxWidth:maxw fast:fast];
            NSMutableArray<NSData *> *frames = [NSMutableArray arrayWithCapacity:timesMs.count];
            for( NSNumber *time in timesMs ) {
                NSData *data = nil;
                NSError *error = nil;
                @autoreleasepool {
                    data = [GetVideoThumbnailPlugin frameFrom:generator timeMs:time.intValue format:format quality:quality error:&error];
                }
                if( data == nil ) {
                    result( [GetVideoThumbnailPlugin thumbnailError:error] );
                    return;
                }
                [frames addObject:data];
            }
            result( frames );
        });
        
    } else if ([@"info" isEqualToString:call.method]) {
        AVURLAsset *asset = [GetVideoThumbnailPlugin assetForURL:url headers:headers];
        [asset loadValuesAsynchronouslyForKeys:@[@"tracks", @"duration"] completionHandler:^{
            NSError *error = nil;
            if( [asset statusOfValueForKey:@"tracks" error:&error] != AVKeyValueStatusLoaded ||
                [asset statusOfValueForKey:@"duration" error:&error] != AVKeyValueStatusLoaded ) {
                result( [GetVideoThumbnailPlugin infoError:error] );
                return;
            }
            AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
            if( track == nil ) {
                result( [GetVideoThumbnailPlugin infoError:nil] );
                return;
            }
            CGAffineTransform transform = track.preferredTransform;
            CGSize size = CGSizeApplyAffineTransform( track.naturalSize, transform );
            long degrees = lround( atan2( transform.b, transform.a ) * 180.0 / M_PI );
            long long durationMs = CMTIME_IS_NUMERIC( asset.duration ) ? llround( CMTimeGetSeconds( asset.duration ) * 1000.0 ) : 0;
            result( @{
                @"durationMs" : @(durationMs),
                @"width" : @(lround( fabs( size.width ) )),
                @"height" : @(lround( fabs( size.height ) )),
                @"rotation" : @(( degrees + 360 ) % 360)
            } );
        }];
        
    } else {
        result(FlutterMethodNotImplemented);
    }
}

/// FNV-1a. Unlike -[NSString hash], it covers the whole string and never changes.
+ (uint32_t)hashOf:(NSString *)string {
    uint32_t hash = 2166136261u;
    for( const char *c = string.UTF8String; c != NULL && *c != '\0'; c++ ) {
        hash = ( hash ^ (uint8_t)*c ) * 16777619u;
    }
    return hash;
}

+ (FlutterError *)thumbnailError:(NSError *)error {
    if( error == nil ) {
        return [FlutterError errorWithCode:@"Thumbnail Error" message:@"Failed to generate the thumbnail" details:nil];
    }
    return [FlutterError errorWithCode:[NSString stringWithFormat:@"Error %ld", (long)error.code]
                               message:error.domain
                               details:error.localizedDescription];
}

+ (FlutterError *)infoError:(NSError *)error {
    if( error == nil ) {
        return [FlutterError errorWithCode:@"Video Error" message:@"No video track found" details:nil];
    }
    return [GetVideoThumbnailPlugin thumbnailError:error];
}

+ (AVURLAsset *)assetForURL:(NSURL *)url headers:(NSMutableDictionary *)headers {
    return [[AVURLAsset alloc] initWithURL:url options: [headers isEqual:[NSNull null]] ? nil : @{@"AVURLAssetHTTPHeaderFieldsKey" : headers}];
}

+ (AVAssetImageGenerator *)generatorForURL:(NSURL *)url headers:(NSMutableDictionary *)headers maxHeight:(int)maxh maxWidth:(int)maxw fast:(BOOL)fast {
    AVAssetImageGenerator *imgGenerator = [[AVAssetImageGenerator alloc] initWithAsset:[GetVideoThumbnailPlugin assetForURL:url headers:headers]];
    
    imgGenerator.appliesPreferredTrackTransform = YES;
    imgGenerator.maximumSize = CGSizeMake((CGFloat)maxw, (CGFloat)maxh);
    imgGenerator.requestedTimeToleranceBefore = fast ? kCMTimePositiveInfinity : kCMTimeZero;
    imgGenerator.requestedTimeToleranceAfter = fast ? kCMTimePositiveInfinity : CMTimeMake(100, 1000);
    return imgGenerator;
}

+ (NSData *)generateThumbnail:(NSURL*)url headers:(NSMutableDictionary*)headers  format:(int)format maxHeight:(int)maxh maxWidth:(int)maxw timeMs:(int)timeMs quality:(int)quality fast:(BOOL)fast error:(NSError **)outError {
    AVAssetImageGenerator *generator = [GetVideoThumbnailPlugin generatorForURL:url headers:headers maxHeight:maxh maxWidth:maxw fast:fast];
    return [GetVideoThumbnailPlugin frameFrom:generator timeMs:timeMs format:format quality:quality error:outError];
}

/// Returns nil on failure. `outError` is set if the frame could not be read from the video.
+ (NSData *)frameFrom:(AVAssetImageGenerator *)imgGenerator timeMs:(int)timeMs format:(int)format quality:(int)quality error:(NSError **)outError {
    NSError *error = nil;
    CGImageRef cgImage = [imgGenerator copyCGImageAtTime:CMTimeMake(timeMs, 1000) actualTime:nil error:&error];
    
    if( cgImage == NULL ) {
        NSLog(@"couldn't generate thumbnail, error:%@", error);
        if( outError != NULL ) {
            *outError = error;
        }
        return nil;
    }
    
    if( format <= 1 ) {
        UIImage *thumbnail = [UIImage imageWithCGImage:cgImage];
        
        CGImageRelease(cgImage);  // CGImageRef won't be released by ARC
        
        if( format == 0 ) {
            CGFloat fQuality = ( CGFloat) ( quality * 0.01 );
            return UIImageJPEGRepresentation( thumbnail, fQuality );
        } else {
            return UIImagePNGRepresentation( thumbnail );
        }
    } else {
        CGColorSpaceRef colorSpace = CGImageGetColorSpace(cgImage);
        if (CGColorSpaceGetModel(colorSpace) != kCGColorSpaceModelRGB) {
            CGImageRelease(cgImage);
            return nil;
        }
        CGImageAlphaInfo ainfo = CGImageGetAlphaInfo( cgImage );
        CGBitmapInfo binfo = CGImageGetBitmapInfo( cgImage );
        
        CGDataProviderRef dataProvider = CGImageGetDataProvider(cgImage);
        CFDataRef imageData = CGDataProviderCopyData(dataProvider);
        UInt8 *rawData = ( UInt8 * ) CFDataGetBytePtr(imageData);
        
        int width = ( int ) CGImageGetWidth(cgImage);
        int height = ( int ) CGImageGetHeight(cgImage);
        int stride = ( int ) CGImageGetBytesPerRow(cgImage);
        size_t ret_size = 0;
        uint8_t *output = NULL;
        
        // preprocess the data for libwebp
        if( ainfo == kCGImageAlphaPremultipliedFirst || ainfo == kCGImageAlphaNoneSkipFirst ) {
            if( ( binfo & kCGBitmapByteOrderMask ) == kCGBitmapByteOrder32Little ) {
                // Little-endian ( iPhone )
                if( quality == 100 )
                    ret_size = WebPEncodeLosslessBGRA(rawData, width, height, stride, &output);
                else
                    ret_size = WebPEncodeBGRA(rawData, width, height, stride, (float)quality, &output);
            } else 
                if( ( binfo & kCGBitmapByteOrderMask ) == kCGBitmapByteOrder32Big ) {
                    // Big-endian ( iPhone Simulator )
                    for(int y = 0;y<height;y++) {
                        uint32_t *p = ( uint32_t * ) ( ( (uint8_t * ) (rawData + y*stride) ) );
                        for(int x = 0; x<width;x++,p++) {
                            uint32_t u = *p;
                            *p = ( ( u << 24 ) & 0xFF000000 ) | ( ( u >> 8 ) & 0x00FFFFFF );
                        }
                    }
                    if( quality == 100 )
                        ret_size = WebPEncodeLosslessRGBA(rawData, width, height, stride, &output);
                    else
                        ret_size = WebPEncodeRGBA(rawData, width, height, stride, (float)quality, &output);
                }
        }
        else {
            NSLog(@"Sorry, don't support this CGImageAlphaInfo: %d", (int) binfo );
        }
        // dataProvider and colorSpace are owned by cgImage and must not be released here.
        CFRelease(imageData);
        CGImageRelease(cgImage);
        
        if (ret_size == 0) {
            WebPFree(output);
            return nil;
        }
        NSData *data = [NSData dataWithBytes:(const void *)output length:ret_size];
        WebPFree(output);
        return( data );
    }
}

@end
