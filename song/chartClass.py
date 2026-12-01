import json
from .noteClass import Note

# Represents one song chart. A chart stores song metadata, timing information,
# and the ordered collection of Note objects that make up the level.
class Chart:
    def __init__(self, title: str, audio_file: str, bpm: float,
                 offset_ms: int = 0, notes=None):
        # Store chart metadata and timing values.
        # Create a new list for each chart when no notes are supplied, preventing
        # one Chart instance from sharing note data with another.
        self.title = title
        self.audio_file = audio_file
        self.bpm = bpm
        self.offset_ms = offset_ms          # delay before beat 0 in the audio
        self.notes = notes if notes is not None else []

    def add_note(self, note: Note):
        # Insert a Note and keep the chart in chronological beat order.
        self.notes.append(note)
        self.notes.sort(key=lambda n: n.position)

    def beat_to_ms(self, beat: float) -> float:
        # Convert a beat position to milliseconds from the start of the audio.
        # Offset milliseconds is added before/after beat zero as configured in
        # this chart.
        return self.offset_ms + beat * 60000 / self.bpm

    def save(self, path: str):
        # Serialize chart metadata and each Note to a human-readable JSON file.
        data = {
            "title": self.title,
            "audio_file": self.audio_file,
            "bpm": self.bpm,
            "offset_ms": self.offset_ms,
            "notes": [n.to_dict() for n in self.notes],
        }
        with open(path, "w") as f:
            json.dump(data, f, indent=2)

    @classmethod
    def load(cls, path: str):
        # Read a saved JSON chart and reconstruct every Note as a Note object.
        with open(path) as f:
            data = json.load(f)
        notes = [Note.from_dict(n) for n in data.pop("notes")]
        return cls(**data, notes=notes)