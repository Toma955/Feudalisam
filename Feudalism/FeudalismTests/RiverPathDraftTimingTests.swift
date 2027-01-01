//
//  RiverPathDraftTimingTests.swift
//  FeudalismTests
//
//  Nacrt rijeke na 200×200 mora ostati jeftin: bez ponovnog uzorkovanja po ćeliji
//  i bez višesekundnog bojanja prije nego editor ponovo primi miš.
//

import Foundation
import Testing
@testable import Feudalism

@Suite("RiverPathDraft timing")
struct RiverPathDraftTimingTests {

    private func loadA() -> GameMap? {
        let url = URL(fileURLWithPath: "/Users/tomababic/PasswordMenager/SeDiOs/Feudalism/Feudalism/Feudalism/Maps/200x200/a.json")
        guard let data = MapFileManager.load(from: url) else { return nil }
        let map = GameMap(rows: data.rows, cols: data.cols)
        map.replacePlacements(data.placements)
        if let cells = data.cells { map.replaceCells(cells) }
        if let vh = data.vertexHeights {
            map.replaceVertexHeights(Dictionary(uniqueKeysWithValues: vh.map { ($0.key, CGFloat($0.value)) }))
        }
        return map
    }

    @Test("river draft paint on 200x200 stays interactive")
    func riverDraftPaintOn200StaysInteractive() throws {
        let map = try #require(loadA(), "a.json was not readable")
        #expect(map.rows == 200)
        #expect(map.cols == 200)

        let draft = RiverPathDraft.fromDrag(pad: .rijeka, row0: 10, col0: 10, row1: 189, col1: 189)
        let tPaint = CFAbsoluteTimeGetCurrent()
        let painted = draft.paintedCells(rows: map.rows, cols: map.cols)
        let paintMs = (CFAbsoluteTimeGetCurrent() - tPaint) * 1000
        #expect(!painted.isEmpty)
        #expect(paintMs < 250, "paintedCells took \(paintMs) ms")

        let state = GameState()
        state.gameMap = map
        state.openMapEditorAfterLoad()
        let tBegin = CFAbsoluteTimeGetCurrent()
        state.beginRiverPathDraft(pad: .rijeka, row0: 10, col0: 10, row1: 189, col1: 189)
        let beginMs = (CFAbsoluteTimeGetCurrent() - tBegin) * 1000
        #expect(state.mapEditorState?.riverPathDraft != nil)
        #expect(beginMs < 500, "beginRiverPathDraft took \(beginMs) ms")

        let versionAfterBegin = state.editorCellsVersion
        let tCurve = CFAbsoluteTimeGetCurrent()
        state.setRiverPathCurve(0.35)
        let curveMs = (CFAbsoluteTimeGetCurrent() - tCurve) * 1000
        #expect(curveMs < 50, "unchanged curve still repainted in \(curveMs) ms")
        #expect(state.editorCellsVersion == versionAfterBegin)

        state.setRiverPathCurve(0.8)
        #expect(state.mapEditorState?.riverPathDraft?.curve == 0.8)
        #expect(state.editorCellsVersion == versionAfterBegin)

        state.finishRiverPathDraft()
        #expect(state.mapEditorState?.riverPathDraft == nil)
        #expect(state.editorCellsVersion > versionAfterBegin)
        #expect(paintMs >= 0 && beginMs >= 0 && curveMs >= 0)
    }
}
