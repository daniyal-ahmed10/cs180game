######
#   KeyboardInput: classic play style input (D F J K -> lanes 0-3)
#   PREREQUISITE for start()/stop():  pip install pynput
######
import time
from .inputSourceClass import InputSource


class KeyboardInput(InputSource):

    DEFAULT_KEYS = {"d": 0, "f": 1, "j": 2, "k": 3}

    def __init__(self, key_map: dict = None):
        super().__init__("keyboard")
        self.key_map = key_map if key_map is not None else dict(self.DEFAULT_KEYS)
        self.key_log = []        # history of every (key, timestamp) pressed, lane keys or not
        self._held = set()       # keys currently held down, so holding a key = one hit
        self._listener = None

    def key_logger(self, key: str, timestamp: float = None):
        """
        Catch a single key press from the user.
        Logs it, and if it's a lane key, emits a hit for that lane.
        Can be called by the pynput listener (start()) or directly by any
        other event loop (pygame, cv2.waitKey, tests, ...).
        Returns the lane hit, or None if the key isn't mapped.
        """
        if timestamp is None:
            timestamp = time.perf_counter()
        key = key.lower()
        self.key_log.append((key, timestamp))

        lane = self.key_map.get(key)
        if lane is not None:
            self.emit(lane, timestamp)
        return lane

    # ---- pynput listener callbacks ----
    def _on_press(self, key):
        char = getattr(key, "char", None)
        if char is None or char in self._held:   # ignore special keys and OS key-repeat
            return
        self._held.add(char)
        self.key_logger(char)

    def _on_release(self, key):
        char = getattr(key, "char", None)
        self._held.discard(char)

    def start(self):
        from pynput import keyboard          # imported here so the class works without pynput
        super().start()
        self._listener = keyboard.Listener(on_press=self._on_press, on_release=self._on_release)
        self._listener.start()

    def stop(self):
        super().stop()
        if self._listener is not None:
            self._listener.stop()
            self._listener = None
        self._held.clear()


if __name__ == "__main__":
    # Manual test: run from the cs180game folder with  python -m inputs.keyboardInputClass
    kb = KeyboardInput()
    kb.start()
    print("Press D F J K (Ctrl+C to quit)")
    try:
        while True:
            for lane, t in kb.poll():
                print(f"lane {lane} hit at {t:.3f}")
            time.sleep(0.01)
    except KeyboardInterrupt:
        kb.stop()
