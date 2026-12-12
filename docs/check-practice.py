"""Structural regressions only. Run device checks in SMOKE.md separately."""
from pathlib import Path
import unittest

sources = Path(__file__).resolve().parents[1] / "App/Sources"
practice = (sources / "ProblemPractice.swift").read_text()
bank = (sources / "ProblemBankView.swift").read_text()
exam = (sources / "StudyExamCenter.swift").read_text()


class PracticeLayout(unittest.TestCase):
    def test_unverified_print_is_add_only(self):
        review = (sources / "MaterialReviewView.swift").read_text()
        retry = review.split("private func reprocessPage()")[1].split("private func save()")[0]
        self.assertIn("!result.isPrintedDraft", retry)
        self.assertIn("result.isPrintedDraft ? .text", retry)
        self.assertIn("canReplace", retry)
        self.assertIn("if draft.isPrintedDraft", review)
        self.assertIn("Сверьте", review)
        self.assertIn("draft.scan", review)
        self.assertIn("scan.cropping(to:", review)

    def test_compact_practice_controls(self):
        controls = practice.split("private var generatorContent")[1].split("private func taskView")[0]
        self.assertNotIn(".pickerStyle(MenuPickerStyle())", controls)
        self.assertIn("sizeCategory.isAccessibilityCategory", controls)
        self.assertIn(".frame(minWidth: 44, minHeight: 44)", practice.split("practiceTabs(compact:")[0])

    def test_originals_in_practice_and_exam(self):
        self.assertIn("PhotoShelf(", bank)
        self.assertIn("PhotoShelf(", exam)
        self.assertIn("PhotoEditor(", (sources / "MaterialLibraryView.swift").read_text())
        self.assertIn("PhotoStrip(", exam.split("private func attemptView")[1].split("private func load")[0])
        editor = (sources / "PhotoPractice.swift").read_text()
        self.assertNotIn("MaterialImporter.read(", editor)
        self.assertIn("MaterialImporter.original(", editor)
        self.assertIn("PhotoCropEditor(", editor)
        self.assertIn("MaterialImporter.paragraphs(", editor)
        self.assertIn("currentTab: PracticeTab = .bank", practice)

    def test_photo_modes_for_every_subject(self):
        self.assertIn("PracticeTab.allCases,", practice)
        self.assertIn("purpose: .theory", practice)
        self.assertIn("purpose: .training", practice)
        self.assertIn("purpose.isExamEntry", exam)
        self.assertIn("case .proofs: return .proof", exam)
        self.assertNotIn("purpose != .practice", exam)

    def test_drive_file_selection_is_independent_of_backup_login(self):
        library = (sources / "MaterialLibraryView.swift").read_text()
        home = (sources / "StudyHomeView.swift").read_text()
        editor = (sources / "PhotoPractice.swift").read_text()
        self.assertIn("DriveFileActions(", library)
        self.assertIn("DriveFileActions(", editor)
        self.assertIn("startsWithDrive: true", home)
        self.assertIn("MaterialImporter.original(from: url)", editor)
        self.assertNotIn("googleAccount", library + editor)
        self.assertIn("https://drive.google.com/drive/my-drive", library)
        self.assertIn(".downloadsDirectory", library)

    def test_answer_survives_tab_change(self):
        self.assertIn("@StateObject private var bankDraft", practice[:3200])
        self.assertIn("draft: bankDraft", practice[:4900])
        self.assertIn("$draft.input", bank[:9500])

    def test_library_displays_all_pages(self):
        library = (sources / "MaterialLibraryView.swift").read_text()
        row = library.split("private func blockRow")[1].split("private func sheetContent")[0]
        self.assertNotIn("anchors.first", row)
        self.assertIn("entry.block.anchors.map", row)
        self.assertIn("block.continuations.map", library)

    def test_source_links(self):
        library = (sources / "MaterialLibraryView.swift").read_text()
        self.assertIn("BlockSourceButton(", library.split("private var libraryContent")[1].split("private var visibleBlocks")[0])
        self.assertIn("showSource(for: item)", bank.split("private var collection")[1].split("private func practice")[0])
        self.assertIn("BlockSourceButton(", exam.split("private var ticketList")[1].split("private func presented")[0])
        self.assertIn("BlockSourceButton(", exam.split("private func attemptView")[1].split("private func load")[0])

    def test_single_resume_target(self):
        row = bank.split("List(filtered)")[1].split("private func practice")[0]
        self.assertNotIn('Button("Продолжить")', row)
        self.assertIn("open(item, attempt: previous)", row)

    def test_persistent_navigation(self):
        self.assertIn("practiceTabs", practice.split("ScrollView")[0][:4000])
        self.assertNotIn("Menu(materialMode", practice[:3000])

    def test_embedded_screens(self):
        self.assertEqual(practice.count("embedded: true"), 2)
        for screen in [bank, exam]:
            self.assertIn("if !embedded", screen.split("var body: some View", 1)[1].split("TopicModePicker(", 1)[0])

    def test_lists_are_outside_parent_scroll(self):
        self.assertNotIn("minHeight: 480", practice[:4000])
        self.assertLess(practice.index("ProblemBankView("), practice.index("ScrollView"))
        self.assertLess(practice.index("StudyExamCenter("), practice.index("ScrollView"))


if __name__ == "__main__":
    unittest.main()
