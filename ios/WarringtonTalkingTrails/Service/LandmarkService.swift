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
    private var landmarksByBeaconMinor: [Int: Landmark]
    private var landmarksByName: [String: Landmark]
    private var landmarksByCategory: [Landmark.Category: [Landmark]]
    private var trailsById: [String: Trail]
    private var trails = [Trail]()
    private var spans: [String: MKCoordinateSpan]

    // Both parks' files are fetched concurrently and each calls processData;
    // keep the merge single-threaded.
    private let queue = DispatchQueue(label: "landmarkService.processData")

    private var locationsById = [String: TrailLocation]()
    // Legacy single-park responses still carry a site-wide Major.
    private var sitesByMajor = [Int: Site]()

    // Merges a park's data into what is already loaded (a re-fetch of the same
    // park replaces its entries by id). imageBase is the URL directory whose
    // images/ folder holds this park's landmark photos.
    public func processData(_ data: WarringtonTalkingTrailsData, imageBase: String = BASE_URL_STRING) {
        queue.sync {
            if let locations = data.locations {
                for location in locations {
                    locationsById[location.id] = location
                }
            } else if let site = data.site {
                sitesByMajor[site.beaconMajorCode] = site
            }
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
            landmarksByBeaconMinor.removeAll()
            landmarksByName.removeAll()
            Landmark.Category.allCases.forEach{c in
                landmarksByCategory[c] = [Landmark]()
            }

            landmarks.forEach{landmark in
                landmarksById[landmark.id] = landmark
                if let minor = landmark.beaconMinor {
                    landmarksByBeaconMinor[minor] = landmark
                }
                landmarksByName[landmark.name] = landmark
                landmarksByCategory[landmark.category]?.append(landmark)
            }

            let beaconRegions = landmarks.compactMap { landmark -> BeaconScanner.Region? in
                guard let minor = landmark.beaconMinor,
                      let minorValue = CLBeaconMinorValue(exactly: minor) else { return nil }
                let location = landmark.location.flatMap { locationsById[$0] }
                guard let major = landmark.beaconMajor ?? location?.beaconMajorCode,
                      let majorValue = CLBeaconMajorValue(exactly: major) else { return nil }
                if let uuid = landmark.iBeaconUUID {
                    return (uuid, majorValue, minorValue)
                }
                guard landmark.altBeaconUUID == nil, let uuid = location?.iBeaconUUID else { return nil }
                return (uuid, majorValue, nil)
            }
            let legacyRegions = sitesByMajor.values.compactMap { site -> BeaconScanner.Region? in
                guard let major = CLBeaconMajorValue(exactly: site.beaconMajorCode) else { return nil }
                return (site.iBeaconUUID, major, nil)
            }
            BeaconScanner.shared.updateBeaconRegions(beaconRegions + legacyRegions)

            trailsById.removeAll()
            for index in 0..<trails.count {
                self.setUpTrail(trail: &trails[index]) // Must set midpoint before putting trail into hash
                trailsById[trails[index].id] = trails[index]
            }
        }
    }
    
    init() {
        landmarksById = [:]
        landmarksByBeaconMinor = [:]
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

    func getLandmarksByCategory(category: Landmark.Category) -> [Landmark] {
        return landmarksByCategory[category]!
    }

    func getLandmarkByName(name: String) -> Landmark?{
        return landmarksByName[name]
    }
    
    func getLandmarkById(id: String) -> Landmark? {
        return landmarksById[id]
    }

    /// The place broadcast by the beacon with this Minor. Places without a
    /// beaconMinor are never returned.
    func getLandmarkByBeaconMinor(_ minor: Int, major: Int? = nil) -> Landmark? {
        guard let landmark = landmarksByBeaconMinor[minor] else { return nil }
        guard let major else { return landmark }
        let locationMajor = landmark.location.flatMap { locationsById[$0]?.beaconMajorCode }
        return (landmark.beaconMajor ?? locationMajor) == major ? landmark : nil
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
