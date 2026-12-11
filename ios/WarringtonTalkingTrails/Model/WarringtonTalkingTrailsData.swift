//
//  WarringtonTalkingTrailsData.swift
//  Lions Pride
//
//  Created by Kevin Grainer on 6/18/20.
//  Copyright © 2020 Chariot Solutions. All rights reserved.
//

import Foundation

struct WarringtonTalkingTrailsData: Codable {
    var locations: [TrailLocation]?
    var landmarks: [Landmark]
    var trails: [Trail]
}

struct TrailLocation: Codable {
    var id: String
    var name: String
    var address: String
}
