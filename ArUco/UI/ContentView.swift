//
//  ContentView.swift
//  ArUco
//
//  Created by Herman Kononets on 5/11/26.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            CameraViewRepresentable()
                .ignoresSafeArea()
        }
    }
}
 
// MARK: - UIViewControllerRepresentable
 
struct CameraViewRepresentable: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> CameraViewController {
        CameraViewController()
    }
 
    func updateUIViewController(_ uiViewController: CameraViewController, context: Context) {}
}
