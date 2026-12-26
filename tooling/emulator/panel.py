"""A deterministic visual approximation, separate from the guest framebuffer."""
from dataclasses import dataclass
import time

# MTK waveform IDs from FBInk/eink/mtk-kindle.h. Timing and retention
# coefficients are tunable approximations, not manufacturer waveform tables.
WAVES = {1: 'DU', 2: 'GC16', 3: 'GL16', 4: 'REAGL', 5: 'REAGLD', 6: 'A2', 7: 'DU4', 8: 'GCK16', 9: 'GLKW16', 10: 'GC16', 11: 'GCK16', 12: 'DUNM'}
# Gray levels, relative duration, residual contrast on a partial update.
PROFILES = {'A2': (2, .55, 1.6), 'DU': (2, .8, 1.15), 'DU4': (4, 1, 1),
            'GL16': (16, 1.5, .7), 'GC16': (16, 2, .35),
            'REAGL': (16, 1.5, .3), 'REAGLD': (16, 2, .2),
            'GCK16': (16, 2, .35), 'GLKW16': (16, 1.5, .7), 'DUNM': (2, .8, 1.15)}
QUANT = {n: bytes(round(round(i*(n-1)/255)*255/(n-1)) for i in range(256))
         for n in (2, 4, 16)}
EXTENDED = bytes([0] + [1]*254 + [0])
INVERSE = bytes(reversed(range(256)))


@dataclass(frozen=True)
class Settings:
    waveform: str = 'Auto'
    latency: int = 120
    ghost: int = 8
    clean: int = 0
    flash: bool = True

    def __post_init__(self):
        if self.waveform not in ('Auto', 'Fast', *PROFILES):
            raise ValueError('Unknown waveform')
        if not (0 <= self.latency <= 500 and 0 <= self.ghost <= 30 and 0 <= self.clean <= 100):
            raise ValueError('Invalid panel settings')


def select_waveform(request, full, night, guest_fast, box, screen, binary, extended):
    """Sangria hwtcon_core_handle_auto_waveform and auto_waveform_replacement."""
    if request == 257:
        if extended:
            wave = 'GLKW16' if night else 'GL16'
        elif binary:
            wave = 'DU'
        else:
            wave = 'GCK16' if night else 'GC16'
        # GC16 partial is eligible, GC16 full is not. Both size limits are strict.
        if (not night and not guest_fast and (wave != 'GC16' or not full)
                and box[2] > screen[2]//3 and box[3] > screen[3]//4):
            return 'REAGL', True
        return wave, full
    # The B/W board converts color requests to the equivalent grayscale mode.
    request = {14: 2, 15: 4, 16: 8, 17: 9}.get(request, request)
    if night:
        request = {2: 8, 4: 9, 13: 9}.get(request, request)
    else:
        request = {8: 2, 9: 4, 12: 1}.get(request, request)
    return WAVES.get(request, 'GC16'), full


class Panel:
    def __init__(self, width, height):
        self.width = width
        self.full = (0, 0, width, height)
        self.visible = bytearray(b'\xff' * (width*height))
        self.target = self.visible.copy()
        # Keep controller history independent of the optical ghosting model.
        self.extended = bytearray(len(self.visible))
        self.partials = 0
        self.initial = True
        self.fast = False

    def refresh(self, box, image, waveform, mode, settings, publish, sleep=time.sleep, flags=0,
                night=False, guest_fast=False):
        x, y, w, h = box
        # Inversion and monochrome are per-update flags, not writes to fb0.
        rows = range(y*self.width+x, (y+h)*self.width+x, self.width)
        for i in rows:
            row = image[i:i+w]
            if night or flags & 1:
                row = row.translate(INVERSE)
            if flags & 2:
                row = row.translate(QUANT[2])
            self.target[i:i+w] = row
        if settings.waveform == 'Fast':
            self.visible[:] = self.target
            self.fast = True
            self.partials = 0
            publish(box, self.visible, 'Fast', 0)
            return

        # UPDATE_MODE_FULL describes the waveform inside the submitted region.
        # Only a simulator cleaning cycle expands a rectangle to the whole panel.
        cycle = self.fast or (not self.initial and settings.clean > 0 and
                              self.partials + 1 >= settings.clean)
        if cycle:
            box = self.full
            x, y, w, h = box
            rows = range(0, len(image), self.width)
        clean = cycle or mode == 1 or waveform == 0
        wave = settings.waveform
        if wave == 'Auto':
            binary = all(not self.target[i:i+w].strip(b'\x00\xff') for i in rows)
            extended = any(1 in self.extended[i:i+w] for i in rows)
            wave, clean = select_waveform(2 if cycle else waveform, clean, night,
                                          guest_fast, box, self.full, binary, extended)
        # Approximate the working buffer's extra histogram bit on REGAL text.
        extra = wave in ('REAGL', 'REAGLD')
        for i in rows:
            self.extended[i:i+w] = (self.target[i:i+w].translate(EXTENDED)
                                    if extra else bytes(w))
        levels, speed, retention = PROFILES[wave]
        direct = wave in ('DU', 'DUNM', 'A2')
        flashable = clean and not direct and wave not in ('REAGL', 'DU4')
        duration = round(settings.latency * (3 if flashable else speed))
        if flashable and settings.flash and not self.initial and duration:
            phase = self.visible.copy()
            for i in rows:
                phase[i:i+w] = phase[i:i+w].translate(INVERSE)
            publish(box, phase, 'Invert', duration)
            sleep(duration*.0003)
            for i in rows:
                phase[i:i+w] = b'\xff'*w
            publish(box, phase, 'Clear', duration)
            sleep(duration*.0003)
            remaining = .0004
        else:
            remaining = .001
        self.partials = 0 if box == self.full and (clean or self.initial) else self.partials + 1
        residue = 0 if clean or self.initial else round(settings.ghost * retention)
        for i in rows:
            source = self.target[i:i+w]
            old = self.visible[i:i+w]
            if wave in ('DU', 'DUNM') and not flags & 2:
                # Direct Update only drives pixels with black or white targets.
                target = bytes(b if b in (0, 255) else a for a, b in zip(old, source))
            else:
                target = source.translate(QUANT[levels])
            if old == target:
                continue
            if residue:
                target = bytes(b + round((a-b)*(residue if a < b else residue/2)/100)
                               for a, b in zip(old, target))
            self.visible[i:i+w] = target
        self.initial = self.fast = False
        sleep(duration * remaining)
        publish(box, self.visible, wave, duration)
