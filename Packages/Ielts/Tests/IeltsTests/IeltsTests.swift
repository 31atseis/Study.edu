import Foundation
import Ielts
import Testing

struct IeltsTests {
    @Test
    func publishedBandBoundaries() {
        #expect(IeltsBands.estimate(raw: 30, section: .listening, track: .academic) == 7)
        #expect(IeltsBands.estimate(raw: 31, section: .reading, track: .academic) == 7)
        #expect(IeltsBands.estimate(raw: 32, section: .reading, track: .academic) == 7)
        #expect(IeltsBands.estimate(raw: 33, section: .reading, track: .academic) == 7.5)
        #expect(IeltsBands.estimate(raw: 15, section: .reading, track: .academic) == 5)
        #expect(IeltsBands.estimate(raw: 15, section: .reading, track: .general) == 4)
        #expect(IeltsBands.estimate(raw: 39, section: .reading, track: .general) == 8.5)
        #expect(IeltsBands.estimate(raw: 40, section: .reading, track: .general) == 9)
        #expect(IeltsBands.estimate(raw: 2, section: .listening, track: .general) == nil)
        #expect(IeltsBands.estimate(raw: 40, section: .writing, track: .academic) == nil)
        let rows = IeltsBands.rows(section: .reading, track: .academic)
        #expect(rows.first?.band == 9)
        #expect(rows.first?.minimum == 39)
        #expect(rows.last?.minimum == 4)
        #expect(IeltsBands.estimate(raw: 41, section: .reading, track: .academic) == nil)
    }

    @Test
    func formatDurations() {
        #expect(IeltsSection.listening.minutes() == 30)
        #expect(IeltsSection.listening.minutes(paperListening: true) == 40)
        #expect(IeltsSection.reading.minutes() == 60)
        #expect(IeltsSection.writing.minutes() == 60)
        #expect(IeltsSection.speaking.minutes(speakingMinutes: 11) == 11)
        #expect(IeltsSection.speaking.minutes(speakingMinutes: 20) == 14)
    }

    @Test
    func shortSetRetainsDraftAndStopsAtDeadline() throws {
        let start = Date(timeIntervalSinceReferenceDate: 25)
        let question = IeltsQuestion(prompt: "Question", acceptedAnswers: ["a red fox", "fox"])
        let set = IeltsSet(title: "Reading", section: .reading, track: .academic, questions: [question])
        var attempt = try #require(IeltsAttempt(exercise: set, minutes: 60, now: start))
        attempt.record(" A  RED FOX ", for: question.id, at: start)
        let durable = try JSONEncoder().encode(attempt)
        var reopened = try JSONDecoder().decode(IeltsAttempt.self, from: durable)
        #expect(reopened.remaining(at: start.addingTimeInterval(95)) == 3505)
        reopened.record("late", for: question.id, at: reopened.deadline)
        #expect(reopened.responses[question.id] == " A  RED FOX ")
        #expect(reopened.correct == 1)
        #expect(reopened.band == nil)
    }

    @Test
    func fullSetConvertsActualCorrectAnswersAndKeepsBlanksIncorrect() throws {
        let now = Date()
        let questions = (1...40).map { IeltsQuestion(prompt: "Question \($0)", acceptedAnswers: ["A"]) }
        let set = IeltsSet(title: "Listening", section: .listening, track: .academic, questions: questions)
        var attempt = try #require(IeltsAttempt(exercise: set, minutes: 30, now: now))
        for question in questions.prefix(35) { attempt.record("a", for: question.id, at: now) }
        attempt.finish()
        attempt.record("A", for: questions[35].id, at: now)
        #expect(attempt.correct == 35)
        #expect(attempt.band == 8)
    }
}
