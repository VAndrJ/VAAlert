//
//  ContentView.swift
//  VAAlertComparison
//
//  Created by VAndrJ on 23.11.2026.
//

import SwiftUI

struct ContentView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UINavigationController {
        UINavigationController(rootViewController: ComparisonViewController())
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}
}

#Preview {
    ContentView()
}
