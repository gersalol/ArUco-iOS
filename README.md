# ArUco Marker Detector — iOS

Real-time ArUco detection with live distance estimation, built with Swift + OpenCV.

---

## Install framework

**Download* framework from https://github.com/opencv/opencv/releases/download/4.12.0/opencv-4.12.0-ios-framework.zip , unzip it and add to the project.

**Check* if it's linked to your target. 


---

## Marker dictionary and size

**Dictionary:** `DICT_6X6_250`. Chosen over the smaller 4×4 variants because the larger bit matrix is more robust against partial occlusion and motion blur, and 250 IDs is more than enough for any practical use. The 6×6 grid also degrades more gracefully under poor lighting than the denser 7×7 variants.

**Physical size:** defaulted to **14 cm** (side length). This value must match the actual printed marker — accuracy scales linearly with it. For the demo the marker was displayed on a 14" MacBook screen and measured with a ruler to verify.

---

## Camera intrinsics

Intrinsics (`fx`, `fy`, `cx`, `cy`) are pulled directly from each `CMSampleBuffer` via `isCameraIntrinsicMatrixDeliveryEnabled` on the capture connection. AVFoundation attaches a `matrix_float3x3` as a sample buffer attachment; the matrix is column-major so `columns.0.x = fx`, `columns.1.y = fy`, `columns.2.x = cx`, `columns.2.y = cy`. This gives per-device, per-preset-accurate intrinsics without any manual calibration. A fallback using a 65° FOV estimate kicks in when intrinsics aren't available (e.g. the simulator).

---

## Observed accuracy

Tested at 30–80 cm range pointing at a 14 cm marker displayed on a laptop screen.

---

## What I'd improve with more time

- **Multi-plane refinement.** `SOLVEPNP_IPPE_SQUARE` assumes a perfectly flat marker.
- **Support for landscape orientation.** The coordinate transform is currently hardcoded for portrait. Listening to `UIDevice.orientationDidChangeNotification` and parameterising the rotation angle would make the overlay work in any orientation.
- **Auto marker-size input.** Users have to edit a constant in code. A small settings screen or an on-screen ruler overlay would make calibration accessible without Xcode.

---

## References and tools

- OpenCV ArUco tutorial — https://docs.opencv.org/4.x/d5/dae/tutorial_aruco_detection.html
- Marker generator — https://chev.me/arucogen
- OpenCV + Swift/iOS bridging setup (Objective-C++ bridging header pattern, `opencv2` framework) — Poorna Chathuranjana, *Integrating OpenCV to your Swift iOS Project in Xcode*, Medium, Jan 2023. https://medium.com/@hdpoorna/integrating-opencv-to-your-swift-ios-project-in-xcode-and-working-with-uiimages-4c614e62ac88
