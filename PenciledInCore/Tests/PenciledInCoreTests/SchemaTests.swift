import Foundation
import SwiftData
import Testing

@testable import PenciledInCore

@MainActor
@Suite("Schema")
struct SchemaTests {
    @Test("The schema holds exactly the watchlist entry and the service selection")
    func modelsAreListed() {
        let names = Schema(PenciledInSchema.models).entities.map(\.name).sorted()

        #expect(names == ["ServiceSelection", "WatchlistEntry"])
    }

    @Test("The CloudKit container identifier is the registered one")
    func containerIdentifier() {
        #expect(PenciledInSchema.cloudKitContainerID == "iCloud.shane.PenciledIn")
    }

    /// CloudKit refuses a schema with a unique constraint, a required
    /// relationship, or a required attribute that has no default value. The
    /// app then fails at launch, so this is checked here instead.
    @Test("Every model meets the CloudKit rules")
    func schemaIsCloudKitCompatible() {
        let schema = Schema(PenciledInSchema.models)

        for entity in schema.entities {
            #expect(entity.uniquenessConstraints.isEmpty, "\(entity.name) has a unique constraint")
            for attribute in entity.attributes {
                #expect(!attribute.isUnique, "\(entity.name).\(attribute.name) is unique")
                #expect(
                    attribute.isOptional || attribute.defaultValue != nil,
                    "\(entity.name).\(attribute.name) is required and has no default value")
            }
            for relationship in entity.relationships {
                #expect(
                    relationship.isOptional,
                    "\(entity.name).\(relationship.name) is a required relationship")
            }
        }
    }

    @Test("The stored media type values are the ones TMDB uses")
    func mediaTypeRawValues() {
        #expect(MediaType.movie.rawValue == "movie")
        #expect(MediaType.tv.rawValue == "tv")
        #expect(MediaType.allCases.count == 2)
    }

    @Test("An unrecognized stored media type reads as a movie")
    func unknownMediaTypeFallsBack() {
        let entry = WatchlistEntry(
            tmdbID: 1, mediaType: .tv, title: "Title", posterPath: nil, dateAdded: .now,
            listID: WatchlistEntry.defaultListID)
        entry.mediaTypeRawValue = "hologram"

        #expect(entry.mediaType == .movie)
    }

    @Test("An in-memory container starts empty and separate from any other")
    func inMemoryContainersAreIsolated() throws {
        let first = try PenciledInSchema.makeContainer(storage: .inMemory)
        let second = try PenciledInSchema.makeContainer(storage: .inMemory)
        try SwiftDataWatchlistStore(modelContext: first.mainContext)
            .add(tmdbID: 603, mediaType: .movie, title: "The Matrix", posterPath: nil)

        #expect(try SwiftDataWatchlistStore(modelContext: first.mainContext).entries().count == 1)
        #expect(try SwiftDataWatchlistStore(modelContext: second.mainContext).entries().isEmpty)
    }
}
