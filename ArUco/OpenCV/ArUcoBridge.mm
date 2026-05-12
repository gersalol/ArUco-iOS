//
//  ArUcoBridge.cpp
//  ArUco
//
//  Created by Herman Kononets on 5/11/26.
//

//
// ArUcoBridge.mm
// Objective-C++ implementation.  Must be compiled as Objective-C++ (.mm extension).
//     opencv2 headers MUST be imported before any Apple / Foundation headers.
//     Mixing order causes obscure min/max / YES/NO macro conflicts.
#import <opencv2/opencv.hpp>
#import <opencv2/objdetect.hpp>
 
#import "ArUcoBridge.h"
#import <CoreVideo/CoreVideo.h>
 
// MARK: - MarkerResult (implementation)
 
@implementation MarkerResult {
    NSInteger _markerId;
    CGPoint   _topLeft, _topRight, _bottomRight, _bottomLeft;
    float     _distanceCm;
}
 
- (NSInteger)markerId    { return _markerId;    }
- (CGPoint)topLeft       { return _topLeft;     }
- (CGPoint)topRight      { return _topRight;    }
- (CGPoint)bottomRight   { return _bottomRight; }
- (CGPoint)bottomLeft    { return _bottomLeft;  }
- (float)distanceCm      { return _distanceCm;  }
 
- (instancetype)initWithId:(NSInteger)markerId
                   topLeft:(CGPoint)tl topRight:(CGPoint)tr
               bottomRight:(CGPoint)br bottomLeft:(CGPoint)bl
                distanceCm:(float)dist {
    self = [super init];
    if (self) {
        _markerId    = markerId;
        _topLeft     = tl;
        _topRight    = tr;
        _bottomRight = br;
        _bottomLeft  = bl;
        _distanceCm  = dist;
    }
    return self;
}
@end
 
// MARK: - Helpers
 
/// Convert a CMSampleBuffer (BGRA pixel format) to a grayscale cv::Mat.
/// Returns an empty Mat on failure.
static cv::Mat sampleBufferToGrayMat(CMSampleBufferRef sampleBuffer) {
    CVImageBufferRef imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer);
    if (!imageBuffer) return cv::Mat();
 
    CVPixelBufferLockBaseAddress(imageBuffer, kCVPixelBufferLock_ReadOnly);
 
    void *baseAddress = CVPixelBufferGetBaseAddress(imageBuffer);
    size_t width      = CVPixelBufferGetWidth(imageBuffer);
    size_t height     = CVPixelBufferGetHeight(imageBuffer);
    size_t bytesPerRow = CVPixelBufferGetBytesPerRow(imageBuffer);
 
    // Build a Mat wrapping the existing pixel data (no copy)
    cv::Mat bgra(
        (int)height, (int)width,
        CV_8UC4, baseAddress, bytesPerRow
    );
 
    cv::Mat gray;
    cv::cvtColor(bgra, gray, cv::COLOR_BGRA2GRAY);
 
    CVPixelBufferUnlockBaseAddress(imageBuffer, kCVPixelBufferLock_ReadOnly);
 
    return gray;
}
 
/// Build a 3×3 camera matrix from a flat 9-element row-major array.
static cv::Mat buildCameraMatrix(NSArray<NSNumber *> *values) {
    cv::Mat mat(3, 3, CV_64F);
    for (int i = 0; i < 9 && i < (int)values.count; i++) {
        mat.at<double>(i / 3, i % 3) = values[i].doubleValue;
    }
    return mat;
}
 
/// Build a 1×5 distortion coefficient vector.
static cv::Mat buildDistCoeffs(NSArray<NSNumber *> *values) {
    cv::Mat mat(1, 5, CV_64F, cv::Scalar(0));
    for (int i = 0; i < 5 && i < (int)values.count; i++) {
        mat.at<double>(0, i) = values[i].doubleValue;
    }
    return mat;
}
 
// MARK: - ArUcoBridge (implementation)
 
@implementation ArUcoBridge
 
+ (NSArray<MarkerResult *> *)detectMarkersInSampleBuffer:(CMSampleBufferRef)sampleBuffer
                                            cameraMatrix:(NSArray<NSNumber *> *)cameraMatrix
                                              distCoeffs:(NSArray<NSNumber *> *)distCoeffs
                                            markerSizeCm:(float)markerSizeCm {
    // ── 1. Convert frame to grayscale ──────────────────────────────────────────
    cv::Mat gray = sampleBufferToGrayMat(sampleBuffer);
    if (gray.empty()) return @[];
 
    // ── 2. Set up ArUco detector ───────────────────────────────────────────────
    // DICT_6X6_250 is a good general-purpose dictionary.
    // Adjust here and regenerate markers at https://chev.me/arucogen if you switch.
    auto dictionary = cv::aruco::getPredefinedDictionary(cv::aruco::DICT_6X6_250);
 
    cv::aruco::DetectorParameters params;
    // Slightly relax corner refinement for better detection on screen-displayed markers
    params.cornerRefinementMethod = cv::aruco::CORNER_REFINE_SUBPIX;
    params.adaptiveThreshWinSizeMin  = 3;
    params.adaptiveThreshWinSizeMax  = 23;
    params.adaptiveThreshWinSizeStep = 4;
 
    cv::aruco::ArucoDetector detector(dictionary, params);
 
    // ── 3. Detect ──────────────────────────────────────────────────────────────
    std::vector<std::vector<cv::Point2f>> corners, rejected;
    std::vector<int> ids;
    detector.detectMarkers(gray, corners, ids, rejected);
 
    if (ids.empty()) return @[];
 
    // ── 4. Pose estimation ─────────────────────────────────────────────────────
    cv::Mat camMat  = buildCameraMatrix(cameraMatrix);
    cv::Mat distMat = buildDistCoeffs(distCoeffs);
 
    // 3-D object points for a square marker of side markerSizeCm
    // Origin at marker centre; corners in marker-local coordinates
    float half = markerSizeCm / 2.0f;
    std::vector<cv::Point3f> objPoints = {
        { -half,  half, 0 },   // top-left
        {  half,  half, 0 },   // top-right
        {  half, -half, 0 },   // bottom-right
        { -half, -half, 0 }    // bottom-left
    };
 
    NSMutableArray<MarkerResult *> *results = [NSMutableArray array];
 
    for (size_t i = 0; i < ids.size(); i++) {
        auto &c = corners[i];   // 4 × Point2f in image coords
 
        // Estimate pose via solvePnP
        cv::Vec3d rvec, tvec;
        bool poseOK = cv::solvePnP(
            objPoints,
            c,
            camMat, distMat,
            rvec, tvec,
            false,
            cv::SOLVEPNP_IPPE_SQUARE   // best for planar square targets
        );
 
        // Distance = Z component of the translation vector (in the unit of markerSizeCm)
        float distCm = poseOK ? (float)tvec[2] : -1.0f;
 
        CGPoint tl = CGPointMake(c[0].x, c[0].y);
        CGPoint tr = CGPointMake(c[1].x, c[1].y);
        CGPoint br = CGPointMake(c[2].x, c[2].y);
        CGPoint bl = CGPointMake(c[3].x, c[3].y);
 
        MarkerResult *result = [[MarkerResult alloc]
            initWithId:ids[i]
               topLeft:tl topRight:tr
           bottomRight:br bottomLeft:bl
            distanceCm:distCm];
 
        [results addObject:result];
    }
 
    return [results copy];
}
 
@end
