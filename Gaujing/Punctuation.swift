import Foundation

/// Q9-style 標點 (punctuation picker): the 23 most-used full-width marks,
/// most-used first. Each entry is the mark plus its Traditional Chinese
/// name, shown as the small label under the mark in the 3x3 grid.
///
/// Source: the Rime version's lua/punct_translator.lua (v0.6), copied
/// verbatim — same order, same names. Trigger: press 0 (numpad or top row)
/// with empty input; pick with 1-9, Space for the first, Esc to dismiss,
/// 0 / Left / Right to page (23 marks = 3 pages: 9 + 9 + 5).
struct PunctuationMark {
/// The full-width mark to insert, e.g. 。.
let mark: String
/// Its Traditional Chinese name, e.g. 句號.
let name: String
}

let punctuationMarks: [PunctuationMark] = [
PunctuationMark(mark: "。", name: "句號"),
PunctuationMark(mark: "，", name: "逗號"),
PunctuationMark(mark: "、", name: "頓號"),
PunctuationMark(mark: "？", name: "問號"),
PunctuationMark(mark: "！", name: "嘆號"),
PunctuationMark(mark: "；", name: "分號"),
PunctuationMark(mark: "：", name: "冒號"),
PunctuationMark(mark: "「", name: "左引號"),
PunctuationMark(mark: "」", name: "右引號"),
PunctuationMark(mark: "『", name: "左雙引號"),
PunctuationMark(mark: "』", name: "右雙引號"),
PunctuationMark(mark: "（", name: "左括號"),
PunctuationMark(mark: "）", name: "右括號"),
PunctuationMark(mark: "", name: "右方括號"),
PunctuationMark(mark: "《", name: "左書名號"),
PunctuationMark(mark: "》", name: "右書名號"),
PunctuationMark(mark: "…", name: "省略號"),
PunctuationMark(mark: "—", name: "破折號"),
PunctuationMark(mark: "～", name: "波浪號"),
PunctuationMark(mark: "·", name: "間隔號"),
PunctuationMark(mark: "〈", name: "左尖括號"),
PunctuationMark(mark: "〉", name: "右尖括號"),
]
