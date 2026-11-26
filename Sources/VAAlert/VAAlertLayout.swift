import UIKit

/// Geometry is expressed in the presenting view's coordinates, never UIScreen.main's.
enum VAAlertLayout {
    static func usableRegion(in bounds: CGRect, divisions: [CGRect]) -> CGRect {
        divisions.reduce(bounds) { available, division in
            let fold = available.intersection(division)
            guard !fold.isNull, !fold.isEmpty else { return available }

            // Book pose: left pane. Tabletop pose: bottom pane. Use the fold's
            // geometry rather than device orientation (which can be locked).
            if division.height > division.width {
                if fold.minX > available.minX {
                    return CGRect(x: available.minX, y: available.minY,
                                  width: fold.minX - available.minX, height: available.height)
                }
                return CGRect(x: fold.maxX, y: available.minY,
                              width: available.maxX - fold.maxX, height: available.height)
            }
            if fold.maxY < available.maxY {
                return CGRect(x: available.minX, y: fold.maxY,
                              width: available.width, height: available.maxY - fold.maxY)
            }
            return CGRect(x: available.minX, y: available.minY,
                          width: available.width, height: fold.minY - available.minY)
        }
    }

    /// Keeps a usable area in the preferred pane, then tries the alternatives.
    /// Returns zero when no area meets the minimum so the caller can end editing.
    static func keyboardRegion(preferred: CGRect, alternatives: [CGRect], avoiding keyboard: CGRect, minimumSize: CGSize) -> CGRect {
        let overlap = preferred.intersection(keyboard)
        guard !overlap.isNull, !overlap.isEmpty else { return preferred }
        func fits(_ region: CGRect) -> Bool {
            region.width >= minimumSize.width && region.height >= minimumSize.height
        }
        let preferredCandidates = unoccludedRegions(in: preferred, excluding: [keyboard]).filter(fits)
        if !preferredCandidates.isEmpty { return largest(in: preferredCandidates) }
        let alternatives = alternatives.flatMap { unoccludedRegions(in: $0, excluding: [keyboard]) }.filter(fits)
        return largest(in: alternatives)
    }

    static func avoidingKeyboard(_ keyboard: CGRect, in region: CGRect) -> CGRect {
        largest(in: unoccludedRegions(in: region, excluding: [keyboard]))
    }

    /// Each result is contiguous and avoids every occlusion, including fold margins.
    static func unoccludedRegions(in bounds: CGRect, excluding occlusions: [CGRect]) -> [CGRect] {
        guard !bounds.isNull, !bounds.isEmpty else { return [] }
        return occlusions.reduce([bounds]) { regions, occlusion in
            regions.flatMap { region -> [CGRect] in
                let overlap = region.intersection(occlusion)
                guard !overlap.isNull, !overlap.isEmpty else { return [region] }
                return [
                    CGRect(x: region.minX, y: region.minY, width: region.width, height: overlap.minY - region.minY),
                    CGRect(x: region.minX, y: overlap.maxY, width: region.width, height: region.maxY - overlap.maxY),
                    CGRect(x: region.minX, y: region.minY, width: overlap.minX - region.minX, height: region.height),
                    CGRect(x: overlap.maxX, y: region.minY, width: region.maxX - overlap.maxX, height: region.height),
                ].filter { !$0.isEmpty }
            }
        }
    }

    private static func largest(in regions: [CGRect]) -> CGRect {
        // Keep the first candidate on ties: preferred pane, then the area above the keyboard.
        regions.reduce(CGRect.zero) { best, candidate in
            candidate.width * candidate.height > best.width * best.height ? candidate : best
        }
    }
}
