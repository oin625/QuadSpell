import AppKit
import SwiftUI

struct TryCashStack: View {
    let pieces: [TryCashPiece]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let notes = pieces.filter { !$0.denomination.isCoin }
        let coins = pieces.filter { $0.denomination.isCoin }
        ZStack {
            if !pieces.isEmpty {
                Ellipse()
                    .fill(.black.opacity(0.14))
                    .frame(width: 108, height: 16)
                    .blur(radius: 7)
                    .offset(y: 30)
            }
            ForEach(Array(notes.enumerated()), id: \.element) { index, note in
                TryCashThumbnail(denomination: note.denomination)
                    .rotationEffect(.degrees(Double(index % 3 - 1) * 7 - 5))
                    .offset(x: CGFloat(index % 3 - 1) * 5, y: 15 - CGFloat(index) * 4.5)
                    .zIndex(Double(index + 1))
                    .transition(.asymmetric(insertion: arrival, removal: .opacity))
            }
            ForEach(Array(coins.enumerated()), id: \.element) { index, coin in
                TryCashThumbnail(denomination: coin.denomination)
                    .rotationEffect(.degrees(Double(index) * 8 - 12))
                    .offset(x: 44 - CGFloat(index) * 15, y: 31 + CGFloat(index % 2) * 5)
                    .zIndex(Double(notes.count + index + 1))
                    .transition(.asymmetric(insertion: arrival,
                        removal: .offset(x: -12, y: -7).combined(with: .scale(scale: 0.45)).combined(with: .opacity)))
            }
        }
        .frame(width: 126, height: 106)
        .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.72), value: pieces)
        .accessibilityHidden(true)
    }

    private var arrival: AnyTransition {
        .offset(x: 14, y: -19).combined(with: .scale(scale: 0.82)).combined(with: .opacity)
    }
}

struct TryCashPiece: Hashable {
    let denomination: TryRMBDenomination
    let index: Int
}

struct TryCashBreakdown {
    struct Entry: Identifiable {
        let denomination: TryRMBDenomination
        let count: Int
        var id: TryRMBDenomination { denomination }
    }

    let entries: [Entry]

    init(amount: Decimal) {
        var exactCents = amount * 100
        var wholeCents = Decimal()
        NSDecimalRound(&wholeCents, &exactCents, 0, .down)
        var cents = max(0, NSDecimalNumber(decimal: wholeCents).intValue)
        var entries: [Entry] = []
        for denomination in TryRMBDenomination.allCases {
            let count = cents / denomination.rawValue
            cents %= denomination.rawValue
            if count > 0 { entries.append(Entry(denomination: denomination, count: count)) }
        }
        self.entries = entries
    }

    var visiblePieces: [TryCashPiece] {
        entries.reversed().flatMap { entry in
            // Show every coin. Keep the paper stack compact even when there are many notes.
            let visibleCount = entry.denomination.isCoin ? entry.count : min(entry.count, entry.denomination == .hundred ? 4 : 2)
            return ((entry.count - visibleCount)..<entry.count).map {
                TryCashPiece(denomination: entry.denomination, index: $0)
            }
        }
    }
}

struct TryCashSpread: View {
    let breakdown: TryCashBreakdown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var laidOut = false

    var body: some View {
        if breakdown.entries.isEmpty {
            Image(systemName: "tray")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 152)
                .accessibilityLabel("暂无票币")
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 148), spacing: 16)], spacing: 12) {
                ForEach(breakdown.entries) { entry in
                    let count = min(entry.count, 6)
                    let isCoin = entry.denomination.isCoin
                    ZStack {
                        ForEach(0..<count, id: \.self) { index in
                            let offset = Double(index) - Double(count - 1) / 2
                            let spread = laidOut || reduceMotion ? 1.0 : 0.0
                            TryCashThumbnail(denomination: entry.denomination, width: isCoin ? 39 : 106)
                                .rotationEffect(.degrees(spread * offset * (isCoin ? 10 : 6)))
                                .offset(x: spread * offset * (isCoin ? 23 : 10), y: spread * Double(index % 2) * 8 - 4)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 84)
                    .overlay(alignment: .bottomTrailing) {
                        if count < entry.count {
                            Text("×\(entry.count.formatted())")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 3)
                                .background(.regularMaterial, in: Capsule())
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(entry.denomination.label)，\(entry.count) \(isCoin ? "枚" : "张")")
                }
            }
            .onAppear {
                withAnimation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.76)) {
                    laidOut = true
                }
            }
        }
    }
}

enum TryRMBDenomination: Int, CaseIterable {
    case hundred = 10_000, fifty = 5_000, twenty = 2_000, ten = 1_000, five = 500, one = 100
    case fiveJiao = 50, oneJiao = 10

    var isCoin: Bool { rawValue < 100 }
    var label: String { isCoin ? "\(rawValue / 10)角" : "¥\(rawValue / 100)" }
    var assetName: String { isCoin ? "coin-\(rawValue).png" : "note-\(rawValue / 100).jpg" }

    // People’s Bank of China fifth-series specimens, reduced to UI thumbnail size.
    // https://www.pbc.gov.cn/rmyh/xbrmb/index.html
    // https://www.pbc.gov.cn/rmyh/2019rmb/index.html
    // https://www.pbc.gov.cn/rmyh/2020rmb/index.html
    static let images: [Self: NSImage] = {
        let sourceResources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources", isDirectory: true)
        let resources = [Bundle.main.resourceURL, sourceResources].compactMap { $0 }
        var images: [Self: NSImage] = [:]
        for denomination in allCases {
            images[denomination] = resources.lazy.compactMap { directory in
                NSImage(contentsOf: directory.appendingPathComponent("Renminbi", isDirectory: true)
                    .appendingPathComponent(denomination.assetName))
            }.first
        }
        return images
    }()
}

private struct TryCashThumbnail: View {
    let denomination: TryRMBDenomination
    var width: CGFloat? = nil

    var body: some View {
        Group {
            if let image = TryRMBDenomination.images[denomination] {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: width ?? (denomination.isCoin ? 27 : 102))
                    .clipShape(RoundedRectangle(cornerRadius: denomination.isCoin ? 14 : 3))
            } else {
                Text(denomination.label)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .padding(6)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .shadow(color: .black.opacity(0.25), radius: 3, x: 0, y: 2)
    }
}
