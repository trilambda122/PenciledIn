import Foundation
import Testing

@testable import PenciledInCore

@Suite("Scores")
struct ScoresTests {
    @Test("Scores keep their values")
    func values() {
        let scores = Scores(imdb: 8.7, rottenTomatoes: 83, metacritic: 73)
        #expect(scores.imdb == 8.7)
        #expect(scores.rottenTomatoes == 83)
        #expect(scores.metacritic == 73)
        #expect(!scores.isEmpty)
    }

    @Test("The ends of each range are allowed")
    func rangeEnds() {
        #expect(Scores(imdb: 0, rottenTomatoes: 0, metacritic: 0).imdb == 0)
        let top = Scores(imdb: 10, rottenTomatoes: 100, metacritic: 100)
        #expect(top.imdb == 10)
        #expect(top.rottenTomatoes == 100)
        #expect(top.metacritic == 100)
    }

    @Test("A score outside its range is dropped")
    func outOfRange() {
        let scores = Scores(imdb: 10.1, rottenTomatoes: 101, metacritic: -1)
        #expect(scores.isEmpty)
        #expect(Scores(imdb: -0.1).imdb == nil)
        #expect(Scores(imdb: .nan).imdb == nil)
        #expect(Scores(imdb: .infinity).imdb == nil)
    }

    @Test("No scores")
    func none() {
        #expect(Scores.none.isEmpty)
        #expect(Scores.none.browsingLine == nil)
        #expect(Scores.none.spokenBrowsingLine == nil)
    }

    @Test("Each score as shown")
    func text() {
        let scores = Scores(imdb: 8, rottenTomatoes: 83, metacritic: 73)
        #expect(scores.imdbText == "8.0")
        #expect(scores.rottenTomatoesText == "83%")
        #expect(scores.metacriticText == "73")
        #expect(Scores(imdb: 7.25).imdbText == "7.2" || Scores(imdb: 7.25).imdbText == "7.3")
    }

    @Test("The browsing line shows IMDb and Rotten Tomatoes, whichever exist")
    func browsingLine() {
        #expect(SampleScores.matrix.browsingLine == "IMDb 8.7 · RT 83%")
        #expect(Scores(imdb: 9.5).browsingLine == "IMDb 9.5")
        #expect(Scores(rottenTomatoes: 96).browsingLine == "RT 96%")
        // Metacritic alone is for the Detail screen.
        #expect(Scores(metacritic: 73).browsingLine == nil)
    }

    @Test("The spoken line spells the sources out")
    func spokenLine() {
        #expect(
            SampleScores.matrix.spokenBrowsingLine == "IMDb 8.7, Rotten Tomatoes 83 percent")
        #expect(Scores(imdb: 9.5).spokenBrowsingLine == "IMDb 9.5")
    }

    @Test("Scores survive being saved and read back")
    func codable() throws {
        let data = try JSONEncoder().encode(SampleScores.breakingBad)
        #expect(try JSONDecoder().decode(Scores.self, from: data) == SampleScores.breakingBad)
    }

    @Test("Reading saved scores drops any outside its range")
    func decodingChecksRanges() throws {
        let data = Data(#"{"imdb": 99.0, "rottenTomatoes": 5000, "metacritic": 73}"#.utf8)
        let scores = try JSONDecoder().decode(Scores.self, from: data)
        #expect(scores == Scores(metacritic: 73))
    }
}
