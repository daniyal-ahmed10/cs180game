from dataclasses import dataclass, asdict

# Represents one playable note in a chart.
# - position is measured in beats from the beginning of the chart.
# - lane identifies the keyboard or hand input target.
# - note_type distinguishes input behavior such as tap or hold.
# - gesture is the optional hand gesture required for motion gameplay.
# - duration is the number of beats a hold note remains active.
@dataclass
class Note:
    position: float          # in beats
    lane: int                # keyboard lane
    note_type: str           # "tap", "hold", etc.
    gesture: str = "none"    # "fist", "open_palm", "peace", ...
    duration: float = 0.0    # in beats, for hold notes

    def to_dict(self):
        # Convert all note fields into a JSON-compatible dictionary.
        # Dataclass fields are copied, so changing the result does not change
        # the original Note instance.
        return asdict(self)

    @classmethod
    def from_dict(cls, d):
        # Recreate a Note from saved chart data. Each dictionary key must
        # correspond to a Note field, while gesture and duration are optional
        # because they have defaults.
        return cls(**d)