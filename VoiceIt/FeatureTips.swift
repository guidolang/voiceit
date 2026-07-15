import SwiftUI
import TipKit

struct AddAndEditTilesTip: Tip {
    @Parameter static var hasCreatedFirstTile: Bool = false

    var title: Text {
        Text("Add and edit tiles")
    }

    var message: Text? {
        Text("Touch and hold a tile to move, edit, or add tiles.")
    }

    var rules: [Rule] {
        #Rule(Self.$hasCreatedFirstTile) { hasCreatedFirstTile in
            hasCreatedFirstTile
        }
    }

    var options: [Option] {
        MaxDisplayCount(1)
    }
}
