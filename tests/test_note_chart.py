import json
import tempfile
import unittest
from pathlib import Path

from song.chartClass import Chart
from song.noteClass import Note


class NoteTests(unittest.TestCase):
    def test_custom_values_are_stored(self):
        note = Note(position=2.5, lane=3, note_type="hold",
                    gesture="peace", duration=1.5)

        self.assertEqual(note.position, 2.5)
        self.assertEqual(note.lane, 3)
        self.assertEqual(note.note_type, "hold")
        self.assertEqual(note.gesture, "peace")
        self.assertEqual(note.duration, 1.5)

    def test_default_optional_values(self):
        note = Note(position=0.0, lane=0, note_type="tap")

        self.assertEqual(note.gesture, "none")
        self.assertEqual(note.duration, 0.0)

    def test_dictionary_round_trip(self):
        original = Note(position=4.25, lane=1, note_type="hold",
                        gesture="open_palm", duration=2.0)

        restored = Note.from_dict(original.to_dict())

        self.assertEqual(restored, original)
        self.assertIsInstance(restored, Note)


class ChartTests(unittest.TestCase):
    def test_new_charts_have_independent_note_lists(self):
        first = Chart("First", "first.mp3", 120)
        second = Chart("Second", "second.mp3", 120)

        first.add_note(Note(1.0, 0, "tap"))

        self.assertEqual(len(first.notes), 1)
        self.assertEqual(second.notes, [])

    def test_add_note_sorts_by_position(self):
        chart = Chart("Test", "test.mp3", 120)
        later = Note(3.0, 2, "tap")
        earlier = Note(1.0, 0, "tap")

        chart.add_note(later)
        chart.add_note(earlier)

        self.assertEqual(chart.notes, [earlier, later])

    def test_beat_to_ms_includes_offset_and_bpm(self):
        chart = Chart("Test", "test.mp3", 120, offset_ms=250)

        self.assertEqual(chart.beat_to_ms(0), 250)
        self.assertEqual(chart.beat_to_ms(1), 750)
        self.assertEqual(chart.beat_to_ms(2.5), 1500)

    def test_save_and_load_preserve_chart_and_notes(self):
        chart = Chart("My Song", "music/song.mp3", 150, offset_ms=100)
        chart.add_note(Note(2.0, 3, "hold", "peace", 1.25))
        chart.add_note(Note(0.5, 1, "tap"))

        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "chart.json"
            chart.save(path)

            with path.open("r", encoding="utf-8") as file:
                saved = json.load(file)

            loaded = Chart.load(path)

        self.assertEqual(saved["title"], "My Song")
        self.assertEqual(saved["audio_file"], "music/song.mp3")
        self.assertEqual(saved["bpm"], 150)
        self.assertEqual(saved["offset_ms"], 100)
        self.assertEqual(saved["notes"][0]["position"], 0.5)
        self.assertEqual(loaded.title, chart.title)
        self.assertEqual(loaded.audio_file, chart.audio_file)
        self.assertEqual(loaded.bpm, chart.bpm)
        self.assertEqual(loaded.offset_ms, chart.offset_ms)
        self.assertEqual(loaded.notes, chart.notes)


if __name__ == "__main__":
    unittest.main()
