import Foundation

/// Compact 16-bit move encoding for high-speed move generation and perft.
/// bits 0..5: from (0..63), bits 6..11: to (0..63), bits 12..14: promo (0=none, 1=N, 2=B, 3=R, 4=Q)
@usableFromInline
internal struct CompactMove: Equatable, Hashable {
    @usableFromInline let raw: UInt16

    @inline(__always)
    init(from: Int, to: Int, promo: UInt16 = 0) {
        self.raw = UInt16(from) | (UInt16(to) << 6) | (promo << 12)
    }

    @inline(__always)
    init(_ move: Move) {
        let p: UInt16
        switch move.promotion {
        case .knight: p = 1
        case .bishop: p = 2
        case .rook: p = 3
        case .queen: p = 4
        case nil, .pawn, .king: p = 0
        }
        self.init(from: move.from.index, to: move.to.index, promo: p)
    }

    @inline(__always) var from: Int { Int(raw & 0x3F) }
    @inline(__always) var to: Int { Int((raw >> 6) & 0x3F) }
    @inline(__always) var promo: UInt16 { (raw >> 12) & 0x7 }

    @inline(__always)
    var move: Move {
        let promoKind: PieceKind?
        switch promo {
        case 1: promoKind = .knight
        case 2: promoKind = .bishop
        case 3: promoKind = .rook
        case 4: promoKind = .queen
        default: promoKind = nil
        }
        return Move(from: Square(index: from), to: Square(index: to), promotion: promoKind)
    }
}

/// Precomputed bitboard attack tables and masks.
internal enum AttackTables {
    static let fileAMask: UInt64 = 0x0101_0101_0101_0101
    static let fileHMask: UInt64 = 0x8080_8080_8080_8080
    static let notFileAMask: UInt64 = ~fileAMask
    static let notFileHMask: UInt64 = ~fileHMask
    static let rank1Mask: UInt64 = 0x0000_0000_0000_00FF
    static let rank2Mask: UInt64 = 0x0000_0000_0000_FF00
    static let rank7Mask: UInt64 = 0x00FF_0000_0000_0000
    static let rank8Mask: UInt64 = 0xFF00_0000_0000_0000

    static let knightAttacks: [UInt64] = {
        var table = [UInt64](repeating: 0, count: 64)
        let deltas = [(-2, -1), (-2, 1), (-1, -2), (-1, 2), (1, -2), (1, 2), (2, -1), (2, 1)]
        for sq in 0..<64 {
            let f = sq & 7
            let r = sq >> 3
            var mask: UInt64 = 0
            for (df, dr) in deltas {
                let nf = f + df
                let nr = r + dr
                if nf >= 0 && nf < 8 && nr >= 0 && nr < 8 {
                    mask |= UInt64(1) << ((nr << 3) | nf)
                }
            }
            table[sq] = mask
        }
        return table
    }()

    static let kingAttacks: [UInt64] = {
        var table = [UInt64](repeating: 0, count: 64)
        let deltas = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]
        for sq in 0..<64 {
            let f = sq & 7
            let r = sq >> 3
            var mask: UInt64 = 0
            for (df, dr) in deltas {
                let nf = f + df
                let nr = r + dr
                if nf >= 0 && nf < 8 && nr >= 0 && nr < 8 {
                    mask |= UInt64(1) << ((nr << 3) | nf)
                }
            }
            table[sq] = mask
        }
        return table
    }()

    /// Squares attacked by a WHITE pawn standing on `sq`.
    static let pawnAttacksWhite: [UInt64] = {
        var table = [UInt64](repeating: 0, count: 64)
        for sq in 0..<64 {
            let f = sq & 7
            let r = sq >> 3
            var mask: UInt64 = 0
            if r < 7 {
                if f > 0 { mask |= UInt64(1) << (((r + 1) << 3) | (f - 1)) }
                if f < 7 { mask |= UInt64(1) << (((r + 1) << 3) | (f + 1)) }
            }
            table[sq] = mask
        }
        return table
    }()

    /// Squares attacked by a BLACK pawn standing on `sq`.
    static let pawnAttacksBlack: [UInt64] = {
        var table = [UInt64](repeating: 0, count: 64)
        for sq in 0..<64 {
            let f = sq & 7
            let r = sq >> 3
            var mask: UInt64 = 0
            if r > 0 {
                if f > 0 { mask |= UInt64(1) << (((r - 1) << 3) | (f - 1)) }
                if f < 7 { mask |= UInt64(1) << (((r - 1) << 3) | (f + 1)) }
            }
            table[sq] = mask
        }
        return table
    }()

    private static func buildRay(df: Int, dr: Int) -> [UInt64] {
        var table = [UInt64](repeating: 0, count: 64)
        for sq in 0..<64 {
            var f = (sq & 7) + df
            var r = (sq >> 3) + dr
            var mask: UInt64 = 0
            while f >= 0 && f < 8 && r >= 0 && r < 8 {
                mask |= UInt64(1) << ((r << 3) | f)
                f += df
                r += dr
            }
            table[sq] = mask
        }
        return table
    }

    static let rayNorth: [UInt64] = buildRay(df: 0, dr: 1)
    static let raySouth: [UInt64] = buildRay(df: 0, dr: -1)
    static let rayEast: [UInt64] = buildRay(df: 1, dr: 0)
    static let rayWest: [UInt64] = buildRay(df: -1, dr: 0)
    static let rayNorthEast: [UInt64] = buildRay(df: 1, dr: 1)
    static let rayNorthWest: [UInt64] = buildRay(df: -1, dr: 1)
    static let raySouthEast: [UInt64] = buildRay(df: 1, dr: -1)
    static let raySouthWest: [UInt64] = buildRay(df: -1, dr: -1)

    /// Castling rights preservation mask indexed by square (0...63).
    static let castlingMask: [UInt8] = {
        var m = [UInt8](repeating: 0x0F, count: 64)
        m[0]  &= ~CastlingRights.whiteQueenside.rawValue // a1
        m[4]  &= ~(CastlingRights.whiteKingside.rawValue | CastlingRights.whiteQueenside.rawValue) // e1
        m[7]  &= ~CastlingRights.whiteKingside.rawValue  // h1
        m[56] &= ~CastlingRights.blackQueenside.rawValue // a8
        m[60] &= ~(CastlingRights.blackKingside.rawValue | CastlingRights.blackQueenside.rawValue) // e8
        m[63] &= ~CastlingRights.blackKingside.rawValue  // h8
        return m
    }()

    @inline(__always)
    static func rookAttacks(square sq: Int, occupancy occ: UInt64) -> UInt64 {
        var attacks: UInt64 = 0

        // North (+8, positive ray)
        let nRay = rayNorth[sq]
        let nBlock = nRay & occ
        attacks |= nBlock != 0 ? (nRay ^ rayNorth[nBlock.trailingZeroBitCount]) : nRay

        // East (+1, positive ray)
        let eRay = rayEast[sq]
        let eBlock = eRay & occ
        attacks |= eBlock != 0 ? (eRay ^ rayEast[eBlock.trailingZeroBitCount]) : eRay

        // South (-8, negative ray)
        let sRay = raySouth[sq]
        let sBlock = sRay & occ
        attacks |= sBlock != 0 ? (sRay ^ raySouth[63 &- sBlock.leadingZeroBitCount]) : sRay

        // West (-1, negative ray)
        let wRay = rayWest[sq]
        let wBlock = wRay & occ
        attacks |= wBlock != 0 ? (wRay ^ rayWest[63 &- wBlock.leadingZeroBitCount]) : wRay

        return attacks
    }

    @inline(__always)
    static func bishopAttacks(square sq: Int, occupancy occ: UInt64) -> UInt64 {
        var attacks: UInt64 = 0

        // NorthEast (+9, positive ray)
        let neRay = rayNorthEast[sq]
        let neBlock = neRay & occ
        attacks |= neBlock != 0 ? (neRay ^ rayNorthEast[neBlock.trailingZeroBitCount]) : neRay

        // NorthWest (+7, positive ray)
        let nwRay = rayNorthWest[sq]
        let nwBlock = nwRay & occ
        attacks |= nwBlock != 0 ? (nwRay ^ rayNorthWest[nwBlock.trailingZeroBitCount]) : nwRay

        // SouthEast (-7, negative ray)
        let seRay = raySouthEast[sq]
        let seBlock = seRay & occ
        attacks |= seBlock != 0 ? (seRay ^ raySouthEast[63 &- seBlock.leadingZeroBitCount]) : seRay

        // SouthWest (-9, negative ray)
        let swRay = raySouthWest[sq]
        let swBlock = swRay & occ
        attacks |= swBlock != 0 ? (swRay ^ raySouthWest[63 &- swBlock.leadingZeroBitCount]) : swRay

        return attacks
    }
}

/// Fast, stack-allocated bitboard chess position used for move generation, attack detection, and perft.
internal struct BitboardPosition {
    var whitePawns: UInt64 = 0
    var whiteKnights: UInt64 = 0
    var whiteBishops: UInt64 = 0
    var whiteRooks: UInt64 = 0
    var whiteQueens: UInt64 = 0
    var whiteKings: UInt64 = 0

    var blackPawns: UInt64 = 0
    var blackKnights: UInt64 = 0
    var blackBishops: UInt64 = 0
    var blackRooks: UInt64 = 0
    var blackQueens: UInt64 = 0
    var blackKings: UInt64 = 0

    var whiteToMove: Bool = true
    var castling: UInt8 = 0
    var epSquare: Int8 = -1 // -1 if none, else 0...63

    init(from position: Position) {
        self.whiteToMove = (position.sideToMove == .white)
        self.castling = position.castling.rawValue
        self.epSquare = position.enPassant.map { Int8($0.index) } ?? -1
        for i in 0..<64 {
            guard let piece = position.board[i] else { continue }
            let bit = UInt64(1) << i
            switch (piece.color, piece.kind) {
            case (.white, .pawn): whitePawns |= bit
            case (.white, .knight): whiteKnights |= bit
            case (.white, .bishop): whiteBishops |= bit
            case (.white, .rook): whiteRooks |= bit
            case (.white, .queen): whiteQueens |= bit
            case (.white, .king): whiteKings |= bit
            case (.black, .pawn): blackPawns |= bit
            case (.black, .knight): blackKnights |= bit
            case (.black, .bishop): blackBishops |= bit
            case (.black, .rook): blackRooks |= bit
            case (.black, .queen): blackQueens |= bit
            case (.black, .king): blackKings |= bit
            }
        }
    }

    @inline(__always)
    var whiteOccupancy: UInt64 {
        whitePawns | whiteKnights | whiteBishops | whiteRooks | whiteQueens | whiteKings
    }

    @inline(__always)
    var blackOccupancy: UInt64 {
        blackPawns | blackKnights | blackBishops | blackRooks | blackQueens | blackKings
    }

    @inline(__always)
    func isSquareAttacked(_ sq: Int, byWhite: Bool) -> Bool {
        let occ = whiteOccupancy | blackOccupancy
        if byWhite {
            // A white pawn attacks `sq` iff it stands on a black-pawn-attack square from `sq`.
            if (AttackTables.pawnAttacksBlack[sq] & whitePawns) != 0 { return true }
            if (AttackTables.knightAttacks[sq] & whiteKnights) != 0 { return true }
            if (AttackTables.kingAttacks[sq] & whiteKings) != 0 { return true }
            let diagAttackers = whiteBishops | whiteQueens
            if diagAttackers != 0 && (AttackTables.bishopAttacks(square: sq, occupancy: occ) & diagAttackers) != 0 {
                return true
            }
            let orthoAttackers = whiteRooks | whiteQueens
            if orthoAttackers != 0 && (AttackTables.rookAttacks(square: sq, occupancy: occ) & orthoAttackers) != 0 {
                return true
            }
            return false
        } else {
            if (AttackTables.pawnAttacksWhite[sq] & blackPawns) != 0 { return true }
            if (AttackTables.knightAttacks[sq] & blackKnights) != 0 { return true }
            if (AttackTables.kingAttacks[sq] & blackKings) != 0 { return true }
            let diagAttackers = blackBishops | blackQueens
            if diagAttackers != 0 && (AttackTables.bishopAttacks(square: sq, occupancy: occ) & diagAttackers) != 0 {
                return true
            }
            let orthoAttackers = blackRooks | blackQueens
            if orthoAttackers != 0 && (AttackTables.rookAttacks(square: sq, occupancy: occ) & orthoAttackers) != 0 {
                return true
            }
            return false
        }
    }

    @inline(__always)
    func isKingInCheck(white: Bool) -> Bool {
        let kings = white ? whiteKings : blackKings
        if kings == 0 { return false }
        return isSquareAttacked(kings.trailingZeroBitCount, byWhite: !white)
    }

    /// Applies a pseudo-legal move and returns the resulting BitboardPosition.
    @inline(__always)
    func applying(_ move: CompactMove) -> BitboardPosition {
        var next = self
        let from = move.from
        let to = move.to
        let fromBit = UInt64(1) << from
        let toBit = UInt64(1) << to
        let notToBit = ~toBit
        let prevEP = Int(self.epSquare)

        next.epSquare = -1
        next.castling &= AttackTables.castlingMask[from] & AttackTables.castlingMask[to]
        next.whiteToMove = !self.whiteToMove

        if self.whiteToMove {
            // Clear any captured black piece on `to`
            next.blackPawns &= notToBit
            next.blackKnights &= notToBit
            next.blackBishops &= notToBit
            next.blackRooks &= notToBit
            next.blackQueens &= notToBit
            next.blackKings &= notToBit

            if (self.whitePawns & fromBit) != 0 {
                next.whitePawns ^= fromBit
                if to == prevEP {
                    // En passant capture: remove black pawn on `to - 8`
                    next.blackPawns &= ~(UInt64(1) << (to &- 8))
                } else if to &- from == 16 {
                    next.epSquare = Int8(from &+ 8)
                }
                switch move.promo {
                case 0: next.whitePawns |= toBit
                case 1: next.whiteKnights |= toBit
                case 2: next.whiteBishops |= toBit
                case 3: next.whiteRooks |= toBit
                case 4: next.whiteQueens |= toBit
                default: next.whitePawns |= toBit
                }
            } else if (self.whiteKnights & fromBit) != 0 {
                next.whiteKnights ^= fromBit | toBit
            } else if (self.whiteBishops & fromBit) != 0 {
                next.whiteBishops ^= fromBit | toBit
            } else if (self.whiteRooks & fromBit) != 0 {
                next.whiteRooks ^= fromBit | toBit
            } else if (self.whiteQueens & fromBit) != 0 {
                next.whiteQueens ^= fromBit | toBit
            } else if (self.whiteKings & fromBit) != 0 {
                next.whiteKings ^= fromBit | toBit
                if from == 4 {
                    if to == 6 {
                        // White kingside castle: h1 (7) -> f1 (5)
                        next.whiteRooks ^= (UInt64(1) << 7) | (UInt64(1) << 5)
                    } else if to == 2 {
                        // White queenside castle: a1 (0) -> d1 (3)
                        next.whiteRooks ^= (UInt64(1) << 0) | (UInt64(1) << 3)
                    }
                }
            }
        } else {
            // Clear any captured white piece on `to`
            next.whitePawns &= notToBit
            next.whiteKnights &= notToBit
            next.whiteBishops &= notToBit
            next.whiteRooks &= notToBit
            next.whiteQueens &= notToBit
            next.whiteKings &= notToBit

            if (self.blackPawns & fromBit) != 0 {
                next.blackPawns ^= fromBit
                if to == prevEP {
                    // En passant capture: remove white pawn on `to + 8`
                    next.whitePawns &= ~(UInt64(1) << (to &+ 8))
                } else if from &- to == 16 {
                    next.epSquare = Int8(from &- 8)
                }
                switch move.promo {
                case 0: next.blackPawns |= toBit
                case 1: next.blackKnights |= toBit
                case 2: next.blackBishops |= toBit
                case 3: next.blackRooks |= toBit
                case 4: next.blackQueens |= toBit
                default: next.blackPawns |= toBit
                }
            } else if (self.blackKnights & fromBit) != 0 {
                next.blackKnights ^= fromBit | toBit
            } else if (self.blackBishops & fromBit) != 0 {
                next.blackBishops ^= fromBit | toBit
            } else if (self.blackRooks & fromBit) != 0 {
                next.blackRooks ^= fromBit | toBit
            } else if (self.blackQueens & fromBit) != 0 {
                next.blackQueens ^= fromBit | toBit
            } else if (self.blackKings & fromBit) != 0 {
                next.blackKings ^= fromBit | toBit
                if from == 60 {
                    if to == 62 {
                        // Black kingside castle: h8 (63) -> f8 (61)
                        next.blackRooks ^= (UInt64(1) << 63) | (UInt64(1) << 61)
                    } else if to == 58 {
                        // Black queenside castle: a8 (56) -> d8 (59)
                        next.blackRooks ^= (UInt64(1) << 56) | (UInt64(1) << 59)
                    }
                }
            }
        }

        return next
    }

    @inline(__always)
    func forEachLegalMove(_ body: (CompactMove) -> Void) {
        let usWhite = whiteToMove
        let ownOcc = usWhite ? whiteOccupancy : blackOccupancy
        let oppOcc = usWhite ? blackOccupancy : whiteOccupancy
        let occ = ownOcc | oppOcc
        let empty = ~occ

        @inline(__always)
        func emitIfLegal(_ m: CompactMove) {
            let next = self.applying(m)
            if !next.isKingInCheck(white: usWhite) {
                body(m)
            }
        }

        @inline(__always)
        func emitPromotions(from: Int, to: Int) {
            // Check legality once since promotion piece kind cannot change king safety of `usWhite`
            let qMove = CompactMove(from: from, to: to, promo: 4)
            let next = self.applying(qMove)
            if !next.isKingInCheck(white: usWhite) {
                body(qMove)
                body(CompactMove(from: from, to: to, promo: 3))
                body(CompactMove(from: from, to: to, promo: 2))
                body(CompactMove(from: from, to: to, promo: 1))
            }
        }

        // 1. Pawns
        if usWhite {
            let pawns = whitePawns
            // Single pushes
            let single = (pawns << 8) & empty
            var promoPush = single & AttackTables.rank8Mask
            while promoPush != 0 {
                let to = promoPush.trailingZeroBitCount
                promoPush &= promoPush &- 1
                emitPromotions(from: to &- 8, to: to)
            }
            var quietPush = single & ~AttackTables.rank8Mask
            while quietPush != 0 {
                let to = quietPush.trailingZeroBitCount
                quietPush &= quietPush &- 1
                emitIfLegal(CompactMove(from: to &- 8, to: to))
            }
            // Double pushes
            var dbl = (((pawns & AttackTables.rank2Mask) << 8) & empty) << 8 & empty
            while dbl != 0 {
                let to = dbl.trailingZeroBitCount
                dbl &= dbl &- 1
                emitIfLegal(CompactMove(from: to &- 16, to: to))
            }
            // Capture west (+7)
            let capW = ((pawns & AttackTables.notFileAMask) << 7) & oppOcc
            var promoCapW = capW & AttackTables.rank8Mask
            while promoCapW != 0 {
                let to = promoCapW.trailingZeroBitCount
                promoCapW &= promoCapW &- 1
                emitPromotions(from: to &- 7, to: to)
            }
            var normalCapW = capW & ~AttackTables.rank8Mask
            while normalCapW != 0 {
                let to = normalCapW.trailingZeroBitCount
                normalCapW &= normalCapW &- 1
                emitIfLegal(CompactMove(from: to &- 7, to: to))
            }
            // Capture east (+9)
            let capE = ((pawns & AttackTables.notFileHMask) << 9) & oppOcc
            var promoCapE = capE & AttackTables.rank8Mask
            while promoCapE != 0 {
                let to = promoCapE.trailingZeroBitCount
                promoCapE &= promoCapE &- 1
                emitPromotions(from: to &- 9, to: to)
            }
            var normalCapE = capE & ~AttackTables.rank8Mask
            while normalCapE != 0 {
                let to = normalCapE.trailingZeroBitCount
                normalCapE &= normalCapE &- 1
                emitIfLegal(CompactMove(from: to &- 9, to: to))
            }
            // En passant (white captures onto rank 6, indices 40...47)
            if epSquare >= 40 && epSquare <= 47 {
                let ep = Int(epSquare)
                var epAttackers = AttackTables.pawnAttacksBlack[ep] & pawns
                while epAttackers != 0 {
                    let from = epAttackers.trailingZeroBitCount
                    epAttackers &= epAttackers &- 1
                    emitIfLegal(CompactMove(from: from, to: ep))
                }
            }
        } else {
            let pawns = blackPawns
            // Single pushes
            let single = (pawns >> 8) & empty
            var promoPush = single & AttackTables.rank1Mask
            while promoPush != 0 {
                let to = promoPush.trailingZeroBitCount
                promoPush &= promoPush &- 1
                emitPromotions(from: to &+ 8, to: to)
            }
            var quietPush = single & ~AttackTables.rank1Mask
            while quietPush != 0 {
                let to = quietPush.trailingZeroBitCount
                quietPush &= quietPush &- 1
                emitIfLegal(CompactMove(from: to &+ 8, to: to))
            }
            // Double pushes
            var dbl = (((pawns & AttackTables.rank7Mask) >> 8) & empty) >> 8 & empty
            while dbl != 0 {
                let to = dbl.trailingZeroBitCount
                dbl &= dbl &- 1
                emitIfLegal(CompactMove(from: to &+ 16, to: to))
            }
            // Capture west (-9)
            let capW = ((pawns & AttackTables.notFileAMask) >> 9) & oppOcc
            var promoCapW = capW & AttackTables.rank1Mask
            while promoCapW != 0 {
                let to = promoCapW.trailingZeroBitCount
                promoCapW &= promoCapW &- 1
                emitPromotions(from: to &+ 9, to: to)
            }
            var normalCapW = capW & ~AttackTables.rank1Mask
            while normalCapW != 0 {
                let to = normalCapW.trailingZeroBitCount
                normalCapW &= normalCapW &- 1
                emitIfLegal(CompactMove(from: to &+ 9, to: to))
            }
            // Capture east (-7)
            let capE = ((pawns & AttackTables.notFileHMask) >> 7) & oppOcc
            var promoCapE = capE & AttackTables.rank1Mask
            while promoCapE != 0 {
                let to = promoCapE.trailingZeroBitCount
                promoCapE &= promoCapE &- 1
                emitPromotions(from: to &+ 7, to: to)
            }
            var normalCapE = capE & ~AttackTables.rank1Mask
            while normalCapE != 0 {
                let to = normalCapE.trailingZeroBitCount
                normalCapE &= normalCapE &- 1
                emitIfLegal(CompactMove(from: to &+ 7, to: to))
            }
            // En passant (black captures onto rank 3, indices 16...23)
            if epSquare >= 16 && epSquare <= 23 {
                let ep = Int(epSquare)
                var epAttackers = AttackTables.pawnAttacksWhite[ep] & pawns
                while epAttackers != 0 {
                    let from = epAttackers.trailingZeroBitCount
                    epAttackers &= epAttackers &- 1
                    emitIfLegal(CompactMove(from: from, to: ep))
                }
            }
        }

        // 2. Knights
        var knights = usWhite ? whiteKnights : blackKnights
        while knights != 0 {
            let from = knights.trailingZeroBitCount
            knights &= knights &- 1
            var targets = AttackTables.knightAttacks[from] & ~ownOcc
            while targets != 0 {
                let to = targets.trailingZeroBitCount
                targets &= targets &- 1
                emitIfLegal(CompactMove(from: from, to: to))
            }
        }

        // 3. Bishops
        var bishops = usWhite ? whiteBishops : blackBishops
        while bishops != 0 {
            let from = bishops.trailingZeroBitCount
            bishops &= bishops &- 1
            var targets = AttackTables.bishopAttacks(square: from, occupancy: occ) & ~ownOcc
            while targets != 0 {
                let to = targets.trailingZeroBitCount
                targets &= targets &- 1
                emitIfLegal(CompactMove(from: from, to: to))
            }
        }

        // 4. Rooks
        var rooks = usWhite ? whiteRooks : blackRooks
        while rooks != 0 {
            let from = rooks.trailingZeroBitCount
            rooks &= rooks &- 1
            var targets = AttackTables.rookAttacks(square: from, occupancy: occ) & ~ownOcc
            while targets != 0 {
                let to = targets.trailingZeroBitCount
                targets &= targets &- 1
                emitIfLegal(CompactMove(from: from, to: to))
            }
        }

        // 5. Queens
        var queens = usWhite ? whiteQueens : blackQueens
        while queens != 0 {
            let from = queens.trailingZeroBitCount
            queens &= queens &- 1
            var targets = (AttackTables.bishopAttacks(square: from, occupancy: occ) |
                           AttackTables.rookAttacks(square: from, occupancy: occ)) & ~ownOcc
            while targets != 0 {
                let to = targets.trailingZeroBitCount
                targets &= targets &- 1
                emitIfLegal(CompactMove(from: from, to: to))
            }
        }

        // 6. King + Castling
        var kings = usWhite ? whiteKings : blackKings
        if kings != 0 {
            let from = kings.trailingZeroBitCount
            kings &= kings &- 1
            var targets = AttackTables.kingAttacks[from] & ~ownOcc
            while targets != 0 {
                let to = targets.trailingZeroBitCount
                targets &= targets &- 1
                emitIfLegal(CompactMove(from: from, to: to))
            }

            if usWhite && from == 4 {
                // White kingside
                if (castling & CastlingRights.whiteKingside.rawValue) != 0,
                   (whiteRooks & (UInt64(1) << 7)) != 0,
                   (occ & ((UInt64(1) << 5) | (UInt64(1) << 6))) == 0,
                   !isSquareAttacked(4, byWhite: false),
                   !isSquareAttacked(5, byWhite: false),
                   !isSquareAttacked(6, byWhite: false) {
                    body(CompactMove(from: 4, to: 6))
                }
                // White queenside
                if (castling & CastlingRights.whiteQueenside.rawValue) != 0,
                   (whiteRooks & (UInt64(1) << 0)) != 0,
                   (occ & ((UInt64(1) << 1) | (UInt64(1) << 2) | (UInt64(1) << 3))) == 0,
                   !isSquareAttacked(4, byWhite: false),
                   !isSquareAttacked(3, byWhite: false),
                   !isSquareAttacked(2, byWhite: false) {
                    body(CompactMove(from: 4, to: 2))
                }
            } else if !usWhite && from == 60 {
                // Black kingside
                if (castling & CastlingRights.blackKingside.rawValue) != 0,
                   (blackRooks & (UInt64(1) << 63)) != 0,
                   (occ & ((UInt64(1) << 61) | (UInt64(1) << 62))) == 0,
                   !isSquareAttacked(60, byWhite: true),
                   !isSquareAttacked(61, byWhite: true),
                   !isSquareAttacked(62, byWhite: true) {
                    body(CompactMove(from: 60, to: 62))
                }
                // Black queenside
                if (castling & CastlingRights.blackQueenside.rawValue) != 0,
                   (blackRooks & (UInt64(1) << 56)) != 0,
                   (occ & ((UInt64(1) << 57) | (UInt64(1) << 58) | (UInt64(1) << 59))) == 0,
                   !isSquareAttacked(60, byWhite: true),
                   !isSquareAttacked(59, byWhite: true),
                   !isSquareAttacked(58, byWhite: true) {
                    body(CompactMove(from: 60, to: 58))
                }
            }
        }
    }

    func legalMoves() -> [Move] {
        var result: [Move] = []
        result.reserveCapacity(40)
        forEachLegalMove { cm in
            result.append(cm.move)
        }
        return result
    }

    func hasAnyLegalMove() -> Bool {
        var found = false
        // Early-exit check could be even faster, or simple loop; legalMoves check is fast enough
        // Actually let's implement a short-circuit version? Even simpler, check in order.
        forEachLegalMove { _ in
            found = true
        }
        return found
    }

    /// Returns true if an en passant capture onto `epSquare` is legally possible.
    func hasLegalEnPassantCapture() -> Bool {
        if whiteToMove {
            guard epSquare >= 40 && epSquare <= 47 else { return false }
            let ep = Int(epSquare)
            var attackers = AttackTables.pawnAttacksBlack[ep] & whitePawns
            while attackers != 0 {
                let from = attackers.trailingZeroBitCount
                attackers &= attackers &- 1
                let next = self.applying(CompactMove(from: from, to: ep))
                if !next.isKingInCheck(white: true) {
                    return true
                }
            }
            return false
        } else {
            guard epSquare >= 16 && epSquare <= 23 else { return false }
            let ep = Int(epSquare)
            var attackers = AttackTables.pawnAttacksWhite[ep] & blackPawns
            while attackers != 0 {
                let from = attackers.trailingZeroBitCount
                attackers &= attackers &- 1
                let next = self.applying(CompactMove(from: from, to: ep))
                if !next.isKingInCheck(white: false) {
                    return true
                }
            }
            return false
        }
    }

    func perft(_ depth: Int) -> Int {
        if depth < 0 { return 0 }
        if depth == 0 { return 1 }
        if depth == 1 {
            var count = 0
            forEachLegalMove { _ in count &+= 1 }
            return count
        }
        var nodes = 0
        forEachLegalMove { move in
            let next = self.applying(move)
            nodes &+= next.perft(depth &- 1)
        }
        return nodes
    }
}
