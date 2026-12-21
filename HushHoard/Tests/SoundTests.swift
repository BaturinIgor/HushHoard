//
//  SoundTests.swift
//  The combo ladder must really climb: every pitched step maps to a pre-rendered file that is in the bundle
//  (AVAudioPlayer.rate only changes the speed; lesson shared by Bloomplot and Panda Falls).
//

import XCTest
@testable import HushHoard

final class SoundTests: XCTestCase {
    private func exists(_ name: String) -> Bool {
        Bundle.main.url(forResource: name, withExtension: "caf", subdirectory: "Audio") != nil
            || Bundle.main.url(forResource: name, withExtension: "caf") != nil
    }

    func testComboLadderUsesDifferentFiles() {
        let steps: [Float] = [0, 2, 4, 5, 7, 9, 11, 12]
        let files = steps.map { Sound.file(.chime, pitch: pow(2, $0 / 12)) }
        XCTAssertEqual(Set(files).count, steps.count, "each combo step needs its own note")
        for f in files { XCTAssertTrue(exists(f), "missing \(f).caf") }
    }

    func testEveryPitchUsedInTheGameHasAFile() {
        var names: [String] = []
        for k in 0..<10 { names.append(Sound.file(.coin, pitch: 1 + Float(k) * 0.05)) }
        for k in 0..<3 { names.append(Sound.file(.chime, pitch: 1 + Float(k) * 0.12)) }
        for k in 0..<3 { names.append(Sound.file(.reveal, pitch: 1 + Float(k) * 0.08)); names.append(Sound.file(.step, pitch: 1 + Float(k) * 0.08)) }
        names.append(Sound.file(.drop, pitch: 1.4)); names.append(Sound.file(.chime, pitch: 1.2))
        for f in Set(names) { XCTAssertTrue(exists(f), "missing \(f).caf") }
        XCTAssertEqual(Sound.file(.triple, pitch: 1.5), Sfx.triple.rawValue, "effects without copies fall back to the plain file")
    }
}
