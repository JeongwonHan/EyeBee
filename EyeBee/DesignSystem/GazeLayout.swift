import SwiftUI

/// Named layout tokens and size calculations for the v2 gaze-first card grid.
enum GazeLayout {
    static let columnCount = 2
    static let rowCount = 2
    /// Vertical breathing room subtracted from the reserved top-peek band so the
    /// peek affordance does not butt against the grid above it.
    static let peekInset: CGFloat = 8

    struct Configuration: Equatable {
        var horizontalGutter: CGFloat = 104
        var verticalGutter: CGFloat = 78
        var sideBand: CGFloat = 104
        var topPeekHeight: CGFloat = 88
        var sentenceBarHeight: CGFloat = 88
        var transitionDuration: TimeInterval = 0.32
        var backDwellDuration: TimeInterval = 0.6

        static let `default` = Configuration()
    }

    struct Metrics: Equatable {
        let containerSize: CGSize
        let cardSize: CGSize
        let horizontalGutter: CGFloat
        let verticalGutter: CGFloat
        let sideBand: CGFloat
        let topPeekHeight: CGFloat
        let sentenceBarHeight: CGFloat

        var gridSize: CGSize {
            CGSize(
                width: cardSize.width * CGFloat(columnCount) + horizontalGutter,
                height: cardSize.height * CGFloat(rowCount) + verticalGutter
            )
        }

        var middleAreaSize: CGSize {
            CGSize(
                width: gridSize.width + sideBand * 2,
                height: gridSize.height
            )
        }
    }

    static func metrics(
        in containerSize: CGSize,
        configuration: Configuration = .default,
        showsTopPeek: Bool = false
    ) -> Metrics {
        let safeWidth = max(0, containerSize.width)
        let safeHeight = max(0, containerSize.height)
        let topPeekHeight = showsTopPeek ? min(configuration.topPeekHeight, safeHeight) : 0
        let sentenceBarHeight = min(configuration.sentenceBarHeight, safeHeight - topPeekHeight)
        let middleAreaHeight = safeHeight - topPeekHeight - sentenceBarHeight
        let sideBand = min(configuration.sideBand, safeWidth / 2)
        let gridWidth = safeWidth - sideBand * 2
        let horizontalGutter = min(configuration.horizontalGutter, gridWidth)
        let verticalGutter = min(configuration.verticalGutter, middleAreaHeight)

        return Metrics(
            containerSize: CGSize(width: safeWidth, height: safeHeight),
            cardSize: CGSize(
                width: (gridWidth - horizontalGutter) / CGFloat(columnCount),
                height: (middleAreaHeight - verticalGutter) / CGFloat(rowCount)
            ),
            horizontalGutter: horizontalGutter,
            verticalGutter: verticalGutter,
            sideBand: sideBand,
            topPeekHeight: topPeekHeight,
            sentenceBarHeight: sentenceBarHeight
        )
    }

    /// Deterministic local frame for one of the four cards in the 2x2 grid.
    /// Keeping hit-test geometry derived from the same metrics as rendering avoids
    /// SwiftUI preference/frame-measurement differences between positioned cards.
    static func cardFrame(at index: Int, metrics: Metrics) -> CGRect? {
        guard index >= 0, index < columnCount * rowCount else { return nil }
        let column = index % columnCount
        let row = index / columnCount
        return CGRect(
            x: metrics.sideBand
                + CGFloat(column) * (metrics.cardSize.width + metrics.horizontalGutter),
            y: metrics.topPeekHeight
                + CGFloat(row) * (metrics.cardSize.height + metrics.verticalGutter),
            width: metrics.cardSize.width,
            height: metrics.cardSize.height
        )
    }

    static func topPeekFrame(metrics: Metrics) -> CGRect {
        CGRect(
            x: metrics.sideBand,
            y: 0,
            width: max(0, metrics.containerSize.width - metrics.sideBand * 2),
            height: max(0, metrics.topPeekHeight - peekInset)
        )
    }

    /// The left/right side-band region (outside the card columns) used as the
    /// conveyor scroll gaze target. Edge overshoot lands here naturally.
    static func sideBandFrame(left: Bool, metrics: Metrics) -> CGRect {
        CGRect(
            x: left ? 0 : metrics.containerSize.width - metrics.sideBand,
            y: metrics.topPeekHeight,
            width: metrics.sideBand,
            height: metrics.gridSize.height
        )
    }
}

/// Supplies v2 card-grid metrics calculated from the size offered by SwiftUI.
struct GazeLayoutReader<Content: View>: View {
    let configuration: GazeLayout.Configuration
    let showsTopPeek: Bool
    @ViewBuilder let content: (GazeLayout.Metrics) -> Content

    init(
        configuration: GazeLayout.Configuration = .default,
        showsTopPeek: Bool = false,
        @ViewBuilder content: @escaping (GazeLayout.Metrics) -> Content
    ) {
        self.configuration = configuration
        self.showsTopPeek = showsTopPeek
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            content(
                GazeLayout.metrics(
                    in: proxy.size,
                    configuration: configuration,
                    showsTopPeek: showsTopPeek
                )
            )
        }
    }
}
