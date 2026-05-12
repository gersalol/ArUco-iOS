//
//  ArUcoBridge.hpp
//  ArUco
//
//  Created by Herman Kononets on 5/11/26.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreMedia/CoreMedia.h>
 
NS_ASSUME_NONNULL_BEGIN
 
// MARK: - MarkerResult
 
/// Describes one detected ArUco marker.
@interface MarkerResult : NSObject
 
/// ArUco marker ID from the dictionary.
@property (nonatomic, readonly) NSInteger markerId;
 
/// Four corner points in image pixel coordinates.
/// Order: top-left, top-right, bottom-right, bottom-left.
@property (nonatomic, readonly) CGPoint topLeft;
@property (nonatomic, readonly) CGPoint topRight;
@property (nonatomic, readonly) CGPoint bottomRight;
@property (nonatomic, readonly) CGPoint bottomLeft;
 
/// Estimated distance from the camera to the marker centre, in centimetres.
/// Returns -1 if pose estimation failed or intrinsics are unavailable.
@property (nonatomic, readonly) float distanceCm;
 
@end
 
// MARK: - ArUcoBridge
 
/// Wraps OpenCV ArUco detection in a plain Objective-C interface.
/// The implementation is in ArUcoBridge.mm (Objective-C++).
@interface ArUcoBridge : NSObject
 
/// Detect ArUco markers (DICT_6X6_250) in a live camera sample buffer.
///
/// @param sampleBuffer       The CMSampleBuffer from AVCaptureVideoDataOutput.
/// @param cameraMatrix       Flattened 3×3 row-major camera intrinsic matrix [fx,0,cx,0,fy,cy,0,0,1].
/// @param distCoeffs         Lens distortion coefficients (5 values). Pass zeros for undistorted frames.
/// @param markerSizeCm       Physical side length of the marker in centimetres.
/// @return Array of MarkerResult objects; empty if no markers are found.
+ (NSArray<MarkerResult *> *)detectMarkersInSampleBuffer:(CMSampleBufferRef)sampleBuffer
                                            cameraMatrix:(NSArray<NSNumber *> *)cameraMatrix
                                              distCoeffs:(NSArray<NSNumber *> *)distCoeffs
                                            markerSizeCm:(float)markerSizeCm;
 
@end
 
NS_ASSUME_NONNULL_END
