import SwiftUI

/// Sistema visual: fonte única de raios, espaçamentos e tipos. As cores ficam em `Theme` e em `Module.tint`.
enum Design {
    enum Radius {
        static let xs: CGFloat = 6
        static let s: CGFloat = 8
        static let m: CGFloat = 10
        static let l: CGFloat = 12
        static let xl: CGFloat = 16
        static let xxl: CGFloat = 20
    }

    enum Space {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 6
        static let m: CGFloat = 8
        static let l: CGFloat = 12
        static let xl: CGFloat = 16
        static let xxl: CGFloat = 20
    }

    enum Typo {
        /// Número grande de destaque (ex.: tamanho liberado).
        static let hero = Font.system(size: 44, weight: .bold, design: .rounded)
        static let metric = Font.system(size: 26, weight: .bold, design: .rounded)
        static let metricSmall = Font.system(size: 20, weight: .bold, design: .rounded)
    }

    enum Material {
        /// Quanto do fundo do tema cobre o desfoque da janela (1 = opaco). Alto o bastante para manter o contraste.
        static let contentOpacity = 0.86
    }
}
