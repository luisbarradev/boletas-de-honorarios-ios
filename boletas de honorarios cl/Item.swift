//
//  Item.swift
//  boletas de honorarios cl
//
//  Created by Francisco Barra on 12-12-26.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
