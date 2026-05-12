//
//  MarkerOverlayView.swift
//  ArUco
//
//  Created by Herman Kononets on 5/11/26.
//

import UIKit
 
// MARK: - DetectedMarker model (shared between Swift layers)
 
struct DetectedMarker {
    let id: Int
    let corners: [CGPoint]   // [topLeft, topRight, bottomRight, bottomLeft]
    let distanceCm: Float
}
 
// MARK: - MarkerOverlayView

final class MarkerOverlayView: UIView {
 
    private var annotations: [Int: MarkerAnnotation] = [:]
 
    
    func update(markers: [DetectedMarker], viewSize: CGSize) {
        let seenIds = Set(markers.map(\.id))
 
        for id in annotations.keys where !seenIds.contains(id) {
            let ann = annotations.removeValue(forKey: id)
            ann?.fadeOut()
        }
    
        for marker in markers {
            if let existing = annotations[marker.id] {
                existing.update(corners: marker.corners, distanceCm: marker.distanceCm)
            } else {
                let annotation = MarkerAnnotation(markerId: marker.id)
                annotation.frame = bounds
                addSubview(annotation)
                annotation.update(corners: marker.corners, distanceCm: marker.distanceCm)
                annotation.fadeIn()
                annotations[marker.id] = annotation
            }
        }
    }
}
 
// MARK: - MarkerAnnotation

private final class MarkerAnnotation: UIView {

    private let outlineLayer = CAShapeLayer()
    private var dotLayers    = [CAShapeLayer]()
 
    private let idLabel   = UILabel()
    private let distLabel = UILabel()
 
    private let accentColor: UIColor
 
    init(markerId: Int) {
        accentColor = UIColor(red: 0.00, green: 1.00, blue: 0.50, alpha: 1)
        super.init(frame: .zero)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        configureLayers()
        configureLabels(markerId: markerId)
    }
 
    required init?(coder: NSCoder) { fatalError() }
 
    private func configureLayers() {
 
        outlineLayer.fillColor       = UIColor.clear.cgColor
        outlineLayer.strokeColor     = accentColor.cgColor
        outlineLayer.lineWidth       = 2.5
        outlineLayer.lineJoin        = .round
        outlineLayer.lineCap         = .round
        outlineLayer.lineDashPattern = [9, 4]
        layer.addSublayer(outlineLayer)
 
        for _ in 0..<4 {
            let dot = CAShapeLayer()
            dot.fillColor   = accentColor.cgColor
            dot.strokeColor = UIColor(white: 0, alpha: 0.7).cgColor
            dot.lineWidth   = 1.0
            layer.addSublayer(dot)
            dotLayers.append(dot)
        }
    }
 
    private func configureLabels(markerId: Int) {
        func style(_ label: UILabel, text: String, color: UIColor) {
            label.text = text
            label.textColor = color
            label.backgroundColor = UIColor(white: 0, alpha: 0.65)
            label.font = .monospacedSystemFont(ofSize: 12, weight: .bold)
            label.layer.cornerRadius = 4
            label.layer.borderWidth  = 1
            label.layer.borderColor  = color.withAlphaComponent(0.5).cgColor
            label.clipsToBounds = true
            label.textAlignment = .center
        }
 
        style(idLabel,   text: " ID \(markerId) ", color: accentColor)
        style(distLabel, text: " -- cm ",          color: UIColor(white: 0.95, alpha: 1))
        distLabel.layer.borderColor = UIColor(white: 1, alpha: 0.2).cgColor
 
        addSubview(idLabel)
        addSubview(distLabel)
    }
 
    func update(corners: [CGPoint], distanceCm: Float) {
        guard corners.count == 4 else { return }
 
        let path = UIBezierPath()
        path.move(to: corners[0])
        corners.dropFirst().forEach { path.addLine(to: $0) }
        path.close()
 
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.06)
        outlineLayer.path = path.cgPath
 
        let r: CGFloat = 5
        for (i, dot) in dotLayers.enumerated() {
            let c = corners[i]
            dot.path = UIBezierPath(
                ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
            ).cgPath
        }
        CATransaction.commit()
 
        // ID badge
        idLabel.sizeToFit()
        let tl = corners[0]
        idLabel.frame.origin = CGPoint(x: tl.x, y: tl.y - idLabel.frame.height - 6)
 
        // Distance badge
        let distText = distanceCm > 0
            ? String(format: " %.1f cm ", distanceCm)
            : " -- cm "
        distLabel.text = distText
        distLabel.sizeToFit()
        let tr = corners[1]
        distLabel.frame.origin = CGPoint(
            x: tr.x - distLabel.frame.width,
            y: tr.y - distLabel.frame.height - 6
        )
    }
 
    func fadeIn() {
        alpha = 0
        UIView.animate(withDuration: 0.15) { self.alpha = 1 }
    }
 
    func fadeOut() {
        UIView.animate(withDuration: 0.25, animations: { self.alpha = 0 }) { _ in
            self.removeFromSuperview()
        }
    }
}
