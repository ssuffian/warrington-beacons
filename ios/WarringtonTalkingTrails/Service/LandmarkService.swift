//
//  LandmarkService.swift
//  WarringtonTalkingTrails
//
//  Created by Kevin Grainer on 4/27/20.
//  Copyright © 2020 Chariot Solutions. All rights reserved.
//

import Foundation
import CoreLocation
import MapKit

let landmarkService = LandmarkService()

class LandmarkService {
    private var landmarks = [Landmark]()
    private var landmarksById: [String: Landmark]
    private var landmarksByBeacon: [BeaconID: Landmark]
    private var landmarksByName: [String: Landmark]
    private var landmarksByCategory: [Landmark.Category: [Landmark]]
    private var trailsById: [String: Trail]
    private var trails = [Trail]()
    private var spans: [String: MKCoordinateSpan]

    // Keep the merge single-threaded; data decodes on a URLSession queue.
    private let queue = DispatchQueue(label: "landmarkService.processData")

    // Merges a park's data into what is already loaded (a re-fetch of the same
    // park replaces its entries by id). imageBase is the URL directory whose
    // images/ folder holds this park's landmark photos.
    public func processData(_ data: WarringtonTalkingTrailsData, imageBase: String = BASE_URL_STRING) {
        queue.sync {
            var newLandmarks = data.landmarks
            for index in newLandmarks.indices {
                newLandmarks[index].imageBase = imageBase
            }
            for landmark in newLandmarks {
                if let existing = landmarks.firstIndex(where: { $0.id == landmark.id }) {
                    landmarks[existing] = landmark
                } else {
                    landmarks.append(landmark)
                }
            }

            var newTrails = data.trails
            for index in newTrails.indices {
                if let existing = trails.firstIndex(where: { $0.id == newTrails[index].id }) {
                    newTrails[index].midCoordinates = newTrails[index].midCoordinates ?? trails[existing].midCoordinates
                    trails[existing] = newTrails[index]
                } else {
                    trails.append(newTrails[index])
                }
            }

            landmarksById.removeAll()
            landmarksByBeacon.removeAll()
            landmarksByName.removeAll()
            Landmark.Category.allCases.forEach{c in
                landmarksByCategory[c] = [Landmark]()
            }

            landmarks.forEach{landmark in
                landmarksById[landmark.id] = landmark
                if let beacon = landmark.beaconID {
                    landmarksByBeacon[beacon] = landmark
                }
                landmarksByName[landmark.name] = landmark
                landmarksByCategory[landmark.category]?.append(landmark)
            }

            BeaconScanner.shared.updateBeaconRegions(LandmarkService.beaconRegions(landmarks))

            trailsById.removeAll()
            for index in 0..<trails.count {
                self.setUpTrail(trail: &trails[index]) // Must set midpoint before putting trail into hash
                trailsById[trails[index].id] = trails[index]
            }
        }
    }
    
    /// CoreLocation sees only iBeacon frames, so each beacon is ranged by its
    /// own iBeaconUUID, Major and Minor. Places without a beacon are skipped.
    static func beaconRegions(_ landmarks: [Landmark]) -> [BeaconScanner.Region] {
        landmarks.compactMap { landmark in
            guard let beacon = landmark.beaconID, let uuid = landmark.iBeaconUUID,
                  let major = CLBeaconMajorValue(exactly: beacon.major),
                  let minor = CLBeaconMinorValue(exactly: beacon.minor) else { return nil }
            return (uuid, major, minor)
        }
    }

    init() {
        landmarksById = [:]
        landmarksByBeacon = [:]
        landmarksByName = [:]
        landmarksByCategory = [:]
        trailsById = [:]
        spans = [:]
    }
    
    func getTrails() -> [Trail] {
        return trails
    }
    
    func getLandmarks() -> [Landmark] {
        return landmarks
    }

    /// Every mapped place and trail point at a location.
    func getPoints(at location: String) -> [CLLocation] {
        let places = landmarks.filter { $0.location == location }.map(\.coordinates)
        let route = trails.filter { $0.location == location }.flatMap(\.boundaryCoordinates)
        return (places + route).map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
    }

    func getLandmarksByCategory(category: Landmark.Category) -> [Landmark] {
        return landmarksByCategory[category]!
    }

    func getLandmarkByName(name: String) -> Landmark?{
        return landmarksByName[name]
    }
    
    func getLandmarkById(id: String) -> Landmark? {
        return landmarksById[id]
    }

    /// The place whose own beacon (v5 beaconMajor and beaconMinor) this is.
    /// Places without a beacon never match; a Major says nothing about location.
    func getLandmark(byBeacon beacon: BeaconID) -> Landmark? {
        return landmarksByBeacon[beacon]
    }

    func getTrailById(id: String) -> Trail? {
        return trailsById[id]
    }

    func getTrailForLandmark(id: String) -> Trail? {
        return trails.first { trail in
            trail.boundaryCoordinates.contains { $0.landmarkId == id }
        }
    }
    
    func getCenterCoordinates(id: String) -> CLLocationCoordinate2D? {
        let landmark = getLandmarkById(id: id)
        if landmark != nil {
            if landmark!.category == .Trail {
                return getTrailForLandmark(id: id).flatMap { getTrailCenterCoordinates(id: $0.id) }
            }
            else {
                return landmark?.locationCoordinate
            }
        }
        return nil
    }
    
    func getTrailCenterCoordinates(id: String) -> CLLocationCoordinate2D? {

        guard let mid = getTrailById(id: id)?.midCoordinates else { return nil }
        return CLLocationCoordinate2D(latitude: mid.latitude, longitude: mid.longitude)
    }

    func getTrailsByLandmarkId(id: String) -> [Trail] {
        let trails = landmarkService.getTrails()

        return trails.filter {
            for coordinate in $0.boundaryCoordinates {
                if coordinate.landmarkId == id {
                    return true
                }
            }
            return false
        }
    }

    func getLandmarksByTrailId(id: String) -> [Landmark] {
        let trail = self.getTrailById(id: id)
        var landmarks = [Landmark]()
        trail?.boundaryCoordinates.forEach { coordinate in
            if let landmarkId = coordinate.landmarkId {
                if let landmark = getLandmarkById(id: landmarkId) {
                    landmarks.append(landmark)
                }
            }
        }
        return landmarks
    }
    
    func getSpanForTrail(trailId: String) -> MKCoordinateSpan? {
        return spans[trailId]
    }
        
    // The midCoordinates was removed from the data partway through in favor of being calculated
    func setUpTrail(trail:inout Trail) {
        // TODO: change this to a self.trails = data.trails.map(...) in processData
        //       to set the midCoordinates on any trail missing them
        if(trail.midCoordinates == nil) {
            var minLat:CLLocationDegrees = 90.0;
            var maxLat:CLLocationDegrees = -90.0;
            var minLon:CLLocationDegrees = 180.0;
            var maxLon:CLLocationDegrees = -180.0;
            // Include the beacon-free start/end so their markers stay in view.
            var points = trail.boundaryCoordinates.map { (latitude: $0.latitude, longitude: $0.longitude) }
            for endpoint in [trail.start, trail.end].compactMap({ $0 }) {
                points.append((latitude: endpoint.latitude, longitude: endpoint.longitude))
            }
            guard !points.isEmpty else { return }
            for loc in points {
                if loc.latitude < minLat {minLat = loc.latitude}
                if loc.longitude < minLon {minLon = loc.longitude}
                if loc.latitude > maxLat {maxLat = loc.latitude}
                if loc.longitude > maxLon {maxLon = loc.longitude}
            }
            let span = MKCoordinateSpan(latitudeDelta:maxLat-minLat, longitudeDelta:maxLon-minLon)
            let center = CLLocationCoordinate2DMake((maxLat - span.latitudeDelta / 2), maxLon - span.longitudeDelta / 2)
            trail.midCoordinates = Coordinates(latitude:center.latitude,longitude:center.longitude)
            // Factor > 1 is because active trail tour map zooms to exactly this and needs some "padding" around the edges
            spans[trail.id] = MKCoordinateSpan(latitudeDelta:span.latitudeDelta*2, longitudeDelta:span.longitudeDelta*2)
        }
    }
}
