//
//  SplashScreenView.swift
//  Van Chess
//

import SwiftUI
import ChessCore
#if canImport(UIKit)
import UIKit
#endif

struct SplashScreenView: View {
    let onFinished: () -> Void

    @State private var logoScale: CGFloat = 0.86
    @State private var logoOpacity: Double = 0.0
    @State private var shimmerPhase: CGFloat = -1.2
    @State private var subtitleOpacity: Double = 0.0
    @State private var finished = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.06, blue: 0.08),
                    Color(red: 0.10, green: 0.11, blue: 0.15),
                    Color(red: 0.04, green: 0.05, blue: 0.07)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            // Ambient golden radial halo
            RadialGradient(
                colors: [VCPalette.gold.opacity(0.22), Color.clear],
                center: .center,
                startRadius: 20,
                endRadius: 320
            )
            .ignoresSafeArea()

            VStack(spacing: 26) {
                ZStack {
                    Circle()
                        .fill(VCPalette.gold.opacity(0.10))
                        .frame(width: 170, height: 170)
                        .overlay(
                            Circle()
                                .stroke(VCPalette.goldGradient, lineWidth: 2)
                        )
                        .shadow(color: VCPalette.gold.opacity(0.28), radius: 26, x: 0, y: 12)

                    splashEmblem
                }
                .scaleEffect(logoScale)
                .opacity(logoOpacity)

                VStack(spacing: 10) {
                    Text("VAN CHESS")
                        .font(.system(size: 46, weight: .bold, design: .serif))
                        .tracking(8)
                        .foregroundStyle(VCPalette.goldGradient)
                        .overlay(
                            GeometryReader { geo in
                                LinearGradient(
                                    colors: [
                                        Color.clear,
                                        Color.white.opacity(0.75),
                                        Color.clear
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                .frame(width: geo.size.width * 0.45)
                                .offset(x: shimmerPhase * geo.size.width)
                            }
                            .mask(
                                Text("VAN CHESS")
                                    .font(.system(size: 46, weight: .bold, design: .serif))
                                    .tracking(8)
                            )
                        )
                        .opacity(logoOpacity)

                    Text("GRANDMASTER 3D & 2D CHESS FOR IPAD")
                        .font(.caption.weight(.semibold))
                        .tracking(3)
                        .foregroundColor(Color.white.opacity(0.65))
                        .opacity(subtitleOpacity)
                }
            }
            .padding(32)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            completeIfNeeded()
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.65)) {
                logoScale = 1.0
                logoOpacity = 1.0
            }
            withAnimation(.easeIn(duration: 0.55).delay(0.30)) {
                subtitleOpacity = 1.0
            }
            withAnimation(.easeInOut(duration: 1.15).delay(0.25)) {
                shimmerPhase = 1.4
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.55) {
                completeIfNeeded()
            }
        }
    }

    @ViewBuilder
    private var splashEmblem: some View {
        #if canImport(UIKit)
        if UIImage(named: "SplashLogo") != nil {
            Image("SplashLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 112, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        } else {
            PieceVectorView(
                piece: Piece(.king, .white),
                theme: BoardTheme.theme(id: "gold_black"),
                style: .royal,
                size: 98
            )
        }
        #else
        PieceVectorView(
            piece: Piece(.king, .white),
            theme: BoardTheme.theme(id: "gold_black"),
            style: .royal,
            size: 98
        )
        #endif
    }

    private func completeIfNeeded() {
        guard !finished else { return }
        finished = true
        onFinished()
    }
}
