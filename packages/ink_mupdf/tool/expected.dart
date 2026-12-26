// Hand-authored expectations for features.py. Dimensions, positions and
// offsets come from PDF page boxes, drawing commands and UTF-16 lengths.

const featurePageBounds = <(double, double)>[
  (220.5, 320.25),
  (480.75, 240.375),
  (311.5, 181.5),
  (251.75, 142.25),
  (260, 370),
  (260, 370),
];

const featurePageTexts = [
  'Ink ink Ink\nacross',
  'pages\nTurn here',
  'Left top\nLeft bottom\nRight top\nRight bottom\nCafe\u0301  fi 📖 LאבגR',
  'EDGE\ninside',
  '',
  '',
];

// Zero-based, end-exclusive UTF-16 offsets within each page.
const featureUnicodeClusters = <(String, int, int)>[
  ('e\u0301', 47, 49),
  ('fi', 51, 53),
  ('📖', 54, 56),
];
const featureCaseInsensitiveHits = <(int, int, int)>[
  (0, 0, 3),
  (0, 4, 7),
  (0, 8, 11),
];
const featureCrossPageHit = (start: (0, 12), end: (1, 5));

const featureLink = (left: 0.0, top: 32.75, right: 49.75, bottom: 60.75);
const featureNamedTarget = (page: 1, x: 0.25, y: 0.75);
const featureOtherTarget = (page: 2, x: 255.25 / 311.5, y: 97.5 / 181.5);

// Visible baselines derived from the source text matrices and page transforms.
// The first EDGE character starts outside the crop at x = -3.5 and has ink
// on both sides of x = 0. The fixture's separate "outside" line is invisible.
const featureTextBaselines = <List<(double, double)>>[
  [(24.75, 87.75), (24.75, 119.75)],
  [(44.625, 84.75), (44.625, 123.75)],
  [
    (32.5, 39.75),
    (32.5, 58.75),
    (159.5, 39.75),
    (159.5, 58.75),
    (32.5, 105.75),
  ],
  [(-3.5, 59.5), (37.25, 84.5)],
  [],
  [],
];

// p1 uses the clockwise, scaled mapping (y - 40.25, x - 30.5) × 1.5.
// The unspecified PDF axes default to the corresponding visible edge.
const featureFitTargets = <(double, double)>[
  (0.25, 0), // FitH
  (0, 0.75), // FitV
  (0.25, 0.25), // FitR
  (0.25, 0), // XYZ with unspecified x in PDF space
  (0, 0), // Fit
];

const featureLinkQuads = <(double, double, double, double)>[
  (79.75, 45.75, 109.75, 60.75),
  (129.75, 63.75, 161.75, 75.75),
];

const featureThumbnail = <int>[
  0,
  0,
  0,
  0,
  96,
  96,
  96,
  96,
  0,
  0,
  0,
  0,
  96,
  96,
  96,
  96,
  160,
  160,
  160,
  160,
  255,
  255,
  255,
  255,
  160,
  160,
  160,
  160,
  255,
  255,
  255,
  255,
];

// At (8, 8), (width - 8, 8), (8, height - 8) and
// (width - 8, height - 8) on each of the first four visible pages.
const featureCornerGray = <int>[0, 127, 191, 63];
