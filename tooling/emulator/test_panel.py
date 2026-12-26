import unittest
from panel import Panel, Settings, select_waveform


class PanelTests(unittest.TestCase):
    def setUp(self):
        self.panel = Panel(4, 1)
        self.events = []
        self.delays = []

    def draw(self, values, wave=257, mode=0, box=(0, 0, 4, 1), flags=0, night=False, **options):
        self.events.clear()
        self.delays.clear()
        self.panel.refresh(box, bytes(values), wave, mode, Settings(**options),
                           lambda b, p, w, t: self.events.append((b, bytes(p), w, t)),
                           self.delays.append, flags=flags, night=night)
        return self.events[-1][1]

    def test_partial_ghost_and_clean(self):
        self.draw([0, 255, 255, 0])
        result = self.draw([255]*4, box=(0, 0, 1, 1), ghost=15)
        self.assertTrue(0 < result[0] < 255)
        self.assertEqual(result[3], 0)
        self.assertEqual(self.draw([255]*4, clean=2), bytes([255]*4))
        self.assertEqual([e[2] for e in self.events], ['Invert', 'Clear', 'GC16'])
        self.assertAlmostEqual(sum(self.delays), .36)

    def test_waveforms(self):
        self.draw([255]*4)
        for wave, name, shades in [(1,'DU',2),(6,'A2',2),(7,'DU4',4),(3,'GL16',4),(2,'GC16',4)]:
            result = self.draw([0, 86, 171, 255], wave, ghost=0, clean=0)
            self.assertEqual(len(set(result)), shades)
            self.assertEqual(self.events[-1][2], name)
        self.draw([0,255,0,255], latency=100, clean=0)
        self.assertEqual(self.events[-1][2:], ('REAGL', 150))
        self.draw([0,12,140,255], latency=100, clean=0)
        self.assertEqual(self.events[-1][2:], ('REAGL', 150))

    def test_fast_and_full(self):
        original = bytes([32,111,213,255])
        self.assertEqual(self.draw(original, waveform='Fast'), original)
        self.assertFalse(self.delays)
        self.draw(original, mode=1, flash=False)
        self.assertEqual(len(self.events), 1)
        self.assertEqual(self.events[-1][2], 'GC16')
        self.draw(original, waveform='A2', latency=0, ghost=0)
        self.assertEqual(self.events[-1][1], bytes([0,0,255,255]))

    def test_regional_flash_and_direct_update(self):
        self.draw([0, 85, 170, 0])
        self.assertEqual(self.draw([255, 120, 30, 255], 1, mode=1),
                         bytes([255, 85, 170, 255]))
        self.assertEqual(len(self.events), 1)
        self.draw([0]*4, 2, mode=1, box=(1, 0, 2, 1))
        self.assertEqual(len(self.events), 3)
        for box, pixels, _, _ in self.events:
            self.assertEqual(box, (1, 0, 2, 1))
            self.assertEqual(pixels[::3], bytes([255, 255]))

    def test_flags_and_regal(self):
        self.assertEqual(self.draw([0, 85, 170, 255], 4, flags=3),
                         bytes([255, 255, 0, 0]))
        self.assertEqual(self.events[-1][2], 'REAGL')
        self.draw([255]*4, 4, mode=1)
        self.assertEqual(len(self.events), 1)

    def test_sangria_auto(self):
        def auto(w, h, binary=False, extended=False, night=False, fast=False, full=False):
            return select_waveform(257, full, night, fast, (0,0,w,h),
                                   (0,0,1272,1696), binary, extended)
        self.assertEqual(auto(93,192,True), ('DU', False))
        self.assertEqual(auto(93,192), ('GC16', False))
        self.assertEqual(auto(93,192,extended=True), ('GL16', False))
        self.assertEqual(auto(424,425), ('GC16', False))
        self.assertEqual(auto(425,424), ('GC16', False))
        self.assertEqual(auto(425,425), ('REAGL', True))
        self.assertEqual(auto(425,425,fast=True), ('GC16', False))
        self.assertEqual(auto(425,425,full=True), ('GC16', True))
        self.assertEqual(auto(425,425,night=True), ('GCK16', False))
        self.assertEqual(auto(425,425,night=True,extended=True), ('GLKW16', False))

    def test_night_mode(self):
        self.assertEqual(self.draw([0,85,170,255], night=True), bytes([255,170,85,0]))
        self.assertEqual(self.events[-1][2], 'GCK16')
