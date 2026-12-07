import Foundation
import Testing
@testable import MobileFlow

struct ProbePathsTests {
    private let root = URL(fileURLWithPath: "/Volumes/OWC/Probe", isDirectory: true)

    @Test func runIDIsUTCStampAndFourHexDigits() {
        let date = Date(timeIntervalSince1970: 1_796_681_730) // 2026-12-07T22:15:30Z
        let id = ProbePaths.makeRunID(date: date, random: 0x3fa2)
        #expect(id == "20261207T221530Z-3fa2")
        #expect(ProbePaths.isValidRunID(id))
    }

    @Test(arguments: ["", "..", "../x", "20261207T221530Z", "20261207T221530Z-3FA2", "20261207T221530Z-3fa2/..", "x20261207T221530Z-3fa2"])
    func malformedRunIDsAreRefused(id: String) {
        #expect(!ProbePaths.isValidRunID(id))
        #expect(throws: ProbePaths.PathError.invalidRunID(id)) {
            _ = try ProbePaths.runFolderURL(destinationRoot: root, runID: id)
        }
    }

    @Test func runFolderIsUnderMobileFlowProbe() throws {
        let run = try ProbePaths.runFolderURL(destinationRoot: root, runID: "20261207T221530Z-3fa2")
        #expect(run.path == "/Volumes/OWC/Probe/MobileFlow-probe/20261207T221530Z-3fa2")
    }

    @Test func destinationNameKeepsOnlyTheLastComponentAndNumbersIt() throws {
        #expect(try ProbePaths.destinationFileName(index: 1, sourceRelativePath: "DCIM/100CANON/_DOO1234.CR3") == "001-_DOO1234.CR3")
        #expect(try ProbePaths.destinationFileName(index: 12, sourceRelativePath: "a.xmp") == "012-a.xmp")
        #expect(try ProbePaths.destinationFileName(index: 2, sourceRelativePath: "../../etc/passwd") == "002-passwd")
    }

    @Test(arguments: ["", "/", "DCIM/..", ".", "DCIM/."])
    func destinationNameRefusesEmptyOrTraversal(path: String) {
        #expect(throws: ProbePaths.PathError.self) {
            _ = try ProbePaths.destinationFileName(index: 1, sourceRelativePath: path)
        }
    }

    @Test func destinationNameRefusesIndexZero() {
        #expect(throws: ProbePaths.PathError.self) {
            _ = try ProbePaths.destinationFileName(index: 0, sourceRelativePath: "a.CR3")
        }
    }

    @Test(arguments: ["", ".", "..", "../x", "a/b", ".hidden", "a\0b", String(repeating: "x", count: 256)])
    func fileNamesThatCouldLeaveTheRunFolderAreRefused(name: String) throws {
        let run = try ProbePaths.runFolderURL(destinationRoot: root, runID: "20261207T221530Z-3fa2")
        #expect(throws: ProbePaths.PathError.self) {
            _ = try ProbePaths.fileURL(in: run, fileName: name)
        }
    }

    @Test func fileURLIsADirectChildOfTheRunFolder() throws {
        let run = try ProbePaths.runFolderURL(destinationRoot: root, runID: "20261207T221530Z-3fa2")
        let file = try ProbePaths.fileURL(in: run, fileName: "001-_DOO1234.CR3")
        #expect(file.path == "/Volumes/OWC/Probe/MobileFlow-probe/20261207T221530Z-3fa2/001-_DOO1234.CR3")
        #expect(ProbePaths.isDirectChild(file, of: run))
        let partial = try ProbePaths.fileURL(in: run, fileName: ProbePaths.partialFileName(for: "001-_DOO1234.CR3"))
        #expect(partial.lastPathComponent == "001-_DOO1234.CR3.mobileflow-partial")
    }

    @Test func directChildRejectsParentsSiblingsAndGrandchildren() {
        let run = URL(fileURLWithPath: "/V/MobileFlow-probe/r", isDirectory: true)
        #expect(!ProbePaths.isDirectChild(URL(fileURLWithPath: "/V/MobileFlow-probe/r/../x"), of: run))
        #expect(!ProbePaths.isDirectChild(URL(fileURLWithPath: "/V/MobileFlow-probe/r/a/b"), of: run))
        #expect(!ProbePaths.isDirectChild(URL(fileURLWithPath: "/V/MobileFlow-probe/rx"), of: run))
        #expect(!ProbePaths.isDirectChild(run, of: run))
    }

    @Test func overlapIsByWholeComponents() {
        let a = URL(fileURLWithPath: "/V/card/DCIM")
        #expect(ProbePaths.overlaps(a, URL(fileURLWithPath: "/V/card/DCIM/100CANON")))
        #expect(ProbePaths.overlaps(URL(fileURLWithPath: "/V/card"), a))
        #expect(ProbePaths.overlaps(a, a))
        #expect(!ProbePaths.overlaps(a, URL(fileURLWithPath: "/V/card/DCIM2")))
        #expect(!ProbePaths.overlaps(a, URL(fileURLWithPath: "/W/card/DCIM")))
    }
}
