import SwiftUI
import GobEngine

/// Where and how a card is drawn.
struct Placement {
    var center: CGPoint
    var rotation = Angle.zero
    var scale: CGFloat = 1
    var faceUp = true
    var z: Double = 0
}

/// All table geometry for a given screen size. Every card is positioned absolutely from here,
/// so moving a card between zones animates it across the table.
///
/// From top to bottom: header, opponents, the table mat (grid of face-up cards with the draw
/// pile beside it), the player's bar, and the player's hand.
///
/// The card size setting enlarges the cards the player reads: their hand and the table cards.
/// The draw pile, the flipped card and everything in miniature stay at the standard size,
/// which leaves the width for the cards that grew.
struct TableMetrics {
    /// Opponents' hands and capture piles, as a fraction of the standard card.
    private static let miniRatio: CGFloat = 0.42
    /// The player's own capture pile, as a fraction of the standard card.
    private static let pileRatio: CGFloat = 0.5

    private static let gridGap: CGFloat = 8
    private static let deckGap: CGFloat = 12

    let size: CGSize
    let seatCount: Int
    /// The person holding the phone. Their hand is along the bottom.
    let humanSeat: Int
    /// The player's hand cards, and the size every card view is rendered at.
    let card: CGSize
    /// The card before the size setting is applied.
    let standardCard: CGSize
    let avatar: CGFloat
    let header: CGRect
    let opponents: CGRect
    let mat: CGRect
    let humanBar: CGRect
    let hand: CGRect
    /// Centre of the draw pile.
    let deck: CGPoint
    /// Where a flipped stock card is shown before it resolves.
    let reveal: CGPoint

    private let handSize: Int
    private let columns: Int
    private let cell: CGSize
    private let gridScale: CGFloat
    private let firstSlot: CGPoint
    /// Scale that draws a card view at the standard size.
    private let standardScale: CGFloat

    init(size: CGSize, seatCount: Int, slotCount: Int, cardScale: CGFloat = 1, humanSeat: Int = 0) {
        self.size = size
        self.seatCount = seatCount
        self.humanSeat = humanSeat
        handSize = RoundState.handSize(playerCount: seatCount)

        let width = min(max(min(size.width * 0.16, size.height * 0.088), 44), 104)
        standardCard = CGSize(width: width, height: width * Card.aspect)
        card = CGSize(width: width * cardScale, height: width * cardScale * Card.aspect)
        standardScale = 1 / cardScale
        avatar = max(40, width * 0.72)

        header = CGRect(x: 0, y: 0, width: size.width, height: 44)
        opponents = CGRect(
            x: 0,
            y: header.maxY,
            width: size.width,
            height: avatar + standardCard.height * Self.miniRatio + 22
        )
        let handHeight = card.height + 44
        hand = CGRect(x: 0, y: size.height - handHeight, width: size.width, height: handHeight)
        humanBar = CGRect(x: 0, y: hand.minY - 58, width: size.width, height: 58)
        mat = CGRect(
            x: 8,
            y: opponents.maxY + 8,
            width: size.width - 16,
            height: max(humanBar.minY - opponents.maxY - 14, standardCard.height)
        )

        // Fit the grid beside the draw pile, with the table cards as large as they can be up to
        // full size. Four columns are tried first and another count has to be clearly better to
        // replace them, so the table only rearranges when it buys noticeably bigger cards.
        let area = CGSize(
            width: mat.width - 20 - standardCard.width - Self.deckGap,
            height: mat.height - 24
        )
        func rowCount(columns: Int) -> Int {
            max(2, (slotCount + columns - 1) / columns)
        }
        var fit = (columns: 4, scale: CGFloat(0))
        for columns in [4, 3, 2, 5, 6, 7, 8] {
            let rows = rowCount(columns: columns)
            let widthLimit = (area.width - CGFloat(columns - 1) * Self.gridGap) / (CGFloat(columns) * card.width)
            let heightLimit = (area.height - CGFloat(rows - 1) * Self.gridGap) / (CGFloat(rows) * card.height)
            let scale = min(1, widthLimit, heightLimit)
            if scale > fit.scale + 0.02 { fit = (columns, scale) }
        }
        columns = fit.columns
        gridScale = max(fit.scale, 0.3)
        cell = CGSize(width: card.width * gridScale, height: card.height * gridScale)

        let rows = rowCount(columns: columns)
        let gridWidth = CGFloat(columns) * cell.width + CGFloat(columns - 1) * Self.gridGap
        let gridHeight = CGFloat(rows) * cell.height + CGFloat(rows - 1) * Self.gridGap
        let groupLeft = mat.midX - (gridWidth + Self.deckGap + standardCard.width) / 2
        firstSlot = CGPoint(x: groupLeft + cell.width / 2, y: mat.midY - gridHeight / 2 + cell.height / 2)

        let deckX = groupLeft + gridWidth + Self.deckGap + standardCard.width / 2
        deck = CGPoint(x: deckX, y: mat.midY + standardCard.height * 0.58)
        reveal = CGPoint(x: deckX, y: mat.midY - standardCard.height * 0.58)
    }

    /// Width of the player's capture pile.
    var pileWidth: CGFloat { standardCard.width * Self.pileRatio }

    // MARK: Anchors

    func slotCenter(_ slot: Int) -> CGPoint {
        CGPoint(
            x: firstSlot.x + CGFloat(slot % columns) * (cell.width + Self.gridGap),
            y: firstSlot.y + CGFloat(slot / columns) * (cell.height + Self.gridGap)
        )
    }

    /// Horizontal centre of an opponent's column. Opponents share the top row evenly.
    func opponentCenterX(seat: Int) -> CGFloat {
        let columns = max(seatCount - 1, 1)
        // Seats after the local player, wrapping around, fill the top row from left to right.
        let index = (seat - humanSeat + seatCount) % seatCount - 1
        return size.width * (CGFloat(index) + 0.5) / CGFloat(columns)
    }

    func opponentBadgeCenter(seat: Int) -> CGPoint {
        CGPoint(x: opponentCenterX(seat: seat), y: opponents.minY + avatar / 2 + 6)
    }

    var stockLabelCenter: CGPoint {
        CGPoint(x: deck.x, y: deck.y + standardCard.height / 2 + 13)
    }

    // MARK: Card placement

    func placement(for card: Card, in zone: CardZone) -> Placement {
        switch zone {
        case .stock(let depth):
            // A slight offset per card gives the pile visible thickness.
            let lift = CGFloat(depth)
            return Placement(
                center: CGPoint(x: deck.x - lift * 0.12, y: deck.y - lift * 0.22),
                scale: standardScale,
                faceUp: false,
                z: Double(depth)
            )

        case .hand(let seat, let index, let count):
            return seat == humanSeat
                ? humanHand(index: index, count: count)
                : opponentHand(seat: seat, index: index, count: count)

        case .layout(let slot):
            return Placement(center: slotCenter(slot), scale: gridScale, z: 150 + Double(slot))

        case .reveal:
            return Placement(center: reveal, scale: 1.08 * standardScale, z: 400)

        case .striking(let slot):
            let target = slotCenter(slot)
            return Placement(
                center: CGPoint(x: target.x + cell.width * 0.3, y: target.y - cell.height * 0.16),
                rotation: .degrees(9),
                scale: gridScale,
                z: 420
            )

        case .pile(let seat, let index):
            // Captured cards land in a loose heap; the scatter is fixed per card.
            let jitter = card.id
            let isHuman = seat == humanSeat
            let anchor = isHuman
                ? CGPoint(x: size.width - 18 - pileWidth / 2, y: humanBar.midY)
                : opponentPileCenter(seat: seat)
            return Placement(
                center: CGPoint(
                    x: anchor.x + CGFloat((jitter * 53) % 7) - 3,
                    y: anchor.y + CGFloat((jitter * 29) % 5) - 2
                ),
                rotation: .degrees(Double((jitter * 37) % 25) - 12),
                scale: (isHuman ? Self.pileRatio : Self.miniRatio) * standardScale,
                z: 60 + Double(index)
            )
        }
    }

    private func humanHand(index: Int, count: Int) -> Placement {
        let middle = CGFloat(count - 1) / 2
        let offset = CGFloat(index) - middle
        let available = size.width - 28 - card.width
        let step = count > 1 ? min(card.width * 0.84, available / CGFloat(count - 1)) : 0
        // A gentle arc: outer cards tilt away and sit a little lower.
        let tilt = min(2.4, 13 / max(middle, 1))
        let drop = 9 / max(middle * middle, 1)
        return Placement(
            center: CGPoint(x: size.width / 2 + offset * step, y: hand.midY + 4 + offset * offset * drop),
            rotation: .degrees(Double(offset * tilt)),
            z: 250 + Double(index)
        )
    }

    private func opponentHand(seat: Int, index: Int, count: Int) -> Placement {
        let row = opponentRow(seat: seat)
        let offset = CGFloat(index) - CGFloat(count - 1) / 2
        return Placement(
            center: CGPoint(x: row.fanCenterX + offset * row.step, y: row.y),
            scale: Self.miniRatio * standardScale,
            faceUp: false,
            z: 250 + Double(index)
        )
    }

    private func opponentPileCenter(seat: Int) -> CGPoint {
        let row = opponentRow(seat: seat)
        return CGPoint(x: row.pileCenterX, y: row.y)
    }

    /// An opponent's cards sit under their badge: the hand fanned on the left, the pile on the right.
    private func opponentRow(seat: Int) -> (fanCenterX: CGFloat, pileCenterX: CGFloat, step: CGFloat, y: CGFloat) {
        let columnWidth = size.width / CGFloat(max(seatCount - 1, 1))
        let mini = standardCard.width * Self.miniRatio
        let gap: CGFloat = 10
        let room = columnWidth - 20 - 2 * mini - gap
        let step = handSize > 1 ? min(mini * 0.42, room / CGFloat(handSize - 1)) : 0
        let fanWidth = mini + CGFloat(handSize - 1) * step
        let left = opponentCenterX(seat: seat) - (fanWidth + gap + mini) / 2
        return (
            fanCenterX: left + fanWidth / 2,
            pileCenterX: left + fanWidth + gap + mini / 2,
            step: step,
            y: opponents.maxY - standardCard.height * Self.miniRatio / 2 - 4
        )
    }
}
