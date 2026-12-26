// Reviewed for a touch-only Paperwhite running ink_ui. New SDK names stay unreviewed.
typedef KindleFit = ({String tier, String reason, bool reviewed});

final kindleFit = _classify();

Map<String, KindleFit> _classify() {
  final result = <String, KindleFit>{};
  void group(
    String tier,
    String reason,
    List<String> names, {
    bool reviewed = false,
  }) {
    for (final name in names) {
      if (result.containsKey(name))
        throw StateError('Duplicate review for $name');
      result[name] = (tier: tier, reason: reason, reviewed: reviewed);
    }
  }

  group(
    'Skip',
    'Apple-specific presentation. Cover the underlying interaction once in ink_ui.',
    [
      'CupertinoActionSheet',
      'CupertinoActionSheetAction',
      'CupertinoActivityIndicator',
      'CupertinoAdaptiveTextSelectionToolbar',
      'CupertinoAlertDialog',
      'CupertinoApp',
      'CupertinoButton',
      'CupertinoCheckbox',
      'CupertinoContextMenu',
      'CupertinoContextMenuAction',
      'CupertinoDatePicker',
      'CupertinoDesktopTextSelectionToolbar',
      'CupertinoDesktopTextSelectionToolbarButton',
      'CupertinoDialogAction',
      'CupertinoExpansionTile',
      'CupertinoFocusHalo',
      'CupertinoFormRow',
      'CupertinoFormSection',
      'CupertinoFullscreenDialogTransition',
      'CupertinoLinearActivityIndicator',
      'CupertinoListSection',
      'CupertinoListTile',
      'CupertinoListTileChevron',
      'CupertinoMagnifier',
      'CupertinoMenuAnchor',
      'CupertinoMenuDivider',
      'CupertinoMenuItem',
      'CupertinoNavigationBar',
      'CupertinoNavigationBarBackButton',
      'CupertinoPageScaffold',
      'CupertinoPageScaffoldBackgroundColor',
      'CupertinoPageTransition',
      'CupertinoPicker',
      'CupertinoPickerDefaultSelectionOverlay',
      'CupertinoPopupSurface',
      'CupertinoRadio',
      'CupertinoScrollbar',
      'CupertinoSearchTextField',
      'CupertinoSegmentedControl',
      'CupertinoSheetTransition',
      'CupertinoSlider',
      'CupertinoSlidingSegmentedControl',
      'CupertinoSliverNavigationBar',
      'CupertinoSliverRefreshControl',
      'CupertinoSpellCheckSuggestionsToolbar',
      'CupertinoSwitch',
      'CupertinoTabBar',
      'CupertinoTabScaffold',
      'CupertinoTabView',
      'CupertinoTextField',
      'CupertinoTextFormFieldRow',
      'CupertinoTextMagnifier',
      'CupertinoTextSelectionToolbar',
      'CupertinoTextSelectionToolbarButton',
      'CupertinoTheme',
      'CupertinoTimerPicker',
      'CupertinoUserInterfaceLevel',
      'InheritedCupertinoTheme',
    ],
  );
  group(
    'Skip',
    'Needs a host platform view, system service or external texture absent from the Kindle runtime.',
    [
      'AndroidView',
      'AndroidViewSurface',
      'AnnotatedRegion',
      'AppKitView',
      'AutofillGroup',
      'DisplayFeatureSubScreen',
      'HtmlElementView',
      'PlatformMenuBar',
      'PlatformSelectableRegionContextMenu',
      'PlatformViewLink',
      'PlatformViewSurface',
      'SensitiveContent',
      'SystemContextMenu',
      'Texture',
      'UiKitView',
    ],
  );
  group(
    'Skip',
    'Desktop pointer or menu conventions. Use tap actions on the Paperwhite.',
    [
      'DesktopTextSelectionToolbar',
      'DesktopTextSelectionToolbarButton',
      'MenuAcceleratorCallbackBinding',
      'MenuAcceleratorLabel',
      'MouseRegion',
    ],
  );
  group(
    'Skip',
    'Continuous motion or scrolling effects would trigger repeated panel updates. Use discrete page or state changes.',
    [
      'CarouselView',
      'FlexibleSpaceBar',
      'FlexibleSpaceBarSettings',
      'GlowingOverscrollIndicator',
      'Hero',
      'HeroControllerScope',
      'HeroMode',
      'ListWheelScrollView',
      'ListWheelViewport',
      'RepeatingAnimationBuilder',
      'SliverFloatingHeader',
      'SliverResizingHeader',
      'StretchEffect',
      'StretchingOverscrollIndicator',
    ],
  );
  group(
    'Skip',
    'These transitions add intermediate frames. The Kindle can show the final layout immediately.',
    [
      'AlignTransition',
      'AnimatedAlign',
      'AnimatedContainer',
      'AnimatedCrossFade',
      'AnimatedDefaultTextStyle',
      'AnimatedFractionallySizedBox',
      'AnimatedGrid',
      'AnimatedIcon',
      'AnimatedList',
      'AnimatedModalBarrier',
      'AnimatedOpacity',
      'AnimatedPadding',
      'AnimatedPhysicalModel',
      'AnimatedPositioned',
      'AnimatedPositionedDirectional',
      'AnimatedRotation',
      'AnimatedScale',
      'AnimatedSize',
      'AnimatedSlide',
      'AnimatedSwitcher',
      'AnimatedTheme',
      'DecoratedBoxTransition',
      'DefaultTextStyleTransition',
      'DualTransitionBuilder',
      'FadeInImage',
      'FadeTransition',
      'MatrixTransition',
      'PositionedTransition',
      'RelativePositionedTransition',
      'RotationTransition',
      'ScaleTransition',
      'SizeTransition',
      'SlideTransition',
      'SliverAnimatedGrid',
      'SliverAnimatedList',
      'SliverAnimatedOpacity',
      'SliverFadeTransition',
      'TweenAnimationBuilder',
    ],
  );
  group(
    'Skip',
    'Requires compositing effects or shadows. Use grayscale fills and borders.',
    [
      'BackdropFilter',
      'BackdropGroup',
      'PhysicalModel',
      'PhysicalShape',
      'ShaderMask',
    ],
  );
  group(
    'Skip',
    'Flutter engine, embedding or inspector integration. Use the ink_ui runtime and simulator tooling.',
    [
      'CheckedModeBanner',
      'DisableWidgetInspectorScope',
      'EnableWidgetInspectorScope',
      'FlutterLogo',
      'PerformanceOverlay',
      'RawView',
      'RenderObjectToWidgetAdapter',
      'RootWidget',
      'View',
      'ViewAnchor',
      'ViewCollection',
      'WidgetInspector',
      'WidgetToRenderBoxAdapter',
    ],
  );
  group(
    'Skip',
    'A separate compatibility wrapper adds little to existing ink_ui controls.',
    [
      'BackButtonIcon',
      'BottomNavigationBar',
      'CloseButtonIcon',
      'DrawerButtonIcon',
      'DropdownButtonHideUnderline',
      'ElevatedButton',
      'EndDrawerButtonIcon',
      'FloatingActionButton',
      'Ink',
      'InkResponse',
      'InkWell',
      'MaterialButton',
      'MergeableMaterial',
      'NavigationIndicator',
      'RawMaterialButton',
    ],
  );
  group(
    'Prioritize',
    'Select book passages for highlights, lookup and copying. Coordinate with touch selection support.',
    [
      'SelectableText',
      'SelectionArea',
      'TextSelectionToolbar',
      'TextSelectionToolbarTextButton',
    ],
  );
  group(
    'Prioritize',
    'Improve page typography, language support and right-to-left reading.',
    [
      'Baseline',
      'DefaultTextHeightBehavior',
      'Directionality',
      'Localizations',
    ],
  );
  group(
    'Prioritize',
    'Preserve reading position or restore navigation after closing a book.',
    ['PageStorage', 'PopScope', 'RestorationScope'],
  );
  group(
    'Prioritize',
    'Fit artwork, draw annotations and clip content to a page or cover.',
    ['ClipRect', 'CustomPaint', 'FittedBox', 'RotatedBox'],
  );
  group(
    'Prioritize',
    'Support reference books, entries with columns and tabular reading statistics.',
    ['DataTable', 'Table', 'TableCell'],
  );
  group('Prioritize', 'Improve editing, library search and form validation.', [
    'Autocomplete',
    'EditableText',
    'Focus',
    'FocusScope',
    'FormField',
    'UndoHistory',
  ]);
  group(
    'Prioritize',
    'Handle long settings pages and show a static position indicator.',
    ['Scrollbar', 'SingleChildScrollView'],
  );
  group(
    'Prioritize',
    'Expose display metrics and adapt reading layouts across device sizes.',
    ['MediaQuery', 'SafeArea'],
  );
  group(
    'Prioritize',
    'Centralize readable type sizes, contrast and shared component styling.',
    ['Theme'],
  );
  group(
    'Prioritize',
    'Build book cover tiles with titles, progress and status indicators.',
    ['Badge', 'GridTile', 'GridTileBar'],
  );
  group(
    'Prioritize',
    'Keep app notices and font licenses accessible offline.',
    ['LicensePage'],
  );
  group(
    'Prioritize',
    '1. Resume reading · Give the existing restoration map a root owner. Persist book ID, position and display settings through an app-provided store.',
    ['RootRestorationScope'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '1. Resume reading · Share a scroll controller between page buttons, scrollbar and content. Preserve explicit controller overrides.',
    ['PrimaryScrollController'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '1. Resume reading · Notify the app after page and scroll changes so it can checkpoint progress without polling.',
    ['NotificationListener'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '1. Resume reading · Load bundled fonts, books and notices through one replaceable source for the simulator and Kindle.',
    ['DefaultAssetBundle'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '2. Passage selection · Replace the hard-coded gray highlight with readable light and dark selection colors.',
    ['DefaultSelectionStyle'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '2. Passage selection · Expose the selected range and bounds to an annotation toolbar across passage rebuilds.',
    ['SelectionListener'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '2. Passage selection · Let adjacent passages coordinate a selection and exclude controls from copied text.',
    ['SelectionContainer'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '2. Passage selection · Show a toolbar above the selection without moving the page. Limit damage to the old and new toolbar bounds.',
    ['Overlay'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '2. Passage selection · Treat a passage and its toolbar as one tap region. An outside tap can then dismiss the selection.',
    ['TapRegionSurface', 'TapRegion'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '3. Forms and settings · Reserve space for labels, hints and validation errors across search and note fields.',
    ['InputDecorator'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '3. Forms and settings · Validate and reset font, spacing and alignment choices using the existing DropdownMenu and FormField.',
    ['DropdownMenuFormField'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '3. Forms and settings · Manage one selected value across a group of reading preferences.',
    ['RadioGroup'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '3. Forms and settings · Keep a keyboard action and its field in the same focus region. Build after TapRegion.',
    ['TextFieldTapRegion'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '3. Forms and settings · Stack dialog actions when large type or translated labels exceed the available width.',
    ['OverflowBar'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '4. Library and history · Page through reading statistics with a bounded number of table rows per screen.',
    ['PaginatedDataTable'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '4. Library and history · Provide a reusable border and grayscale background for covers, shelf labels and annotations. Share Container painting.',
    ['DecoratedBox'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '4. Library and history · Mirror start and end offsets for book badges and margin notes in right-to-left layouts.',
    ['PositionedDirectional'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '1. Popups · Tie overlay content to its owner and block taps through open menus. Test dismissal, route changes and removal while visible.',
    ['OverlayPortal', 'ModalBarrier'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '2. Anchors · Position menus beside a word or button using layout coordinates. Update on page or layout changes, hide detached targets and avoid idle frames.',
    ['CompositedTransformTarget', 'CompositedTransformFollower', 'MenuAnchor'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '3. Reading · Reuse cross-paragraph selection and reported bounds. Place lookup, highlight and note actions above or below the selection, with shared grayscale styling.',
    ['SelectableRegion', 'AdaptiveTextSelectionToolbar', 'TextSelectionTheme'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '4. Search · Show recent queries on open and matching books or notes after keyboard submission. Reuse SearchBar and the dismissible overlay.',
    ['SearchAnchor'],
    reviewed: true,
  );
  group(
    'Defer',
    'SelectableRegion already spans text passages. Expose registration when a custom selectable element such as an inline annotation needs it.',
    ['SelectionRegistrarScope'],
    reviewed: true,
  );
  group(
    'Later',
    'Reuse the reader position store when lazy lists need to retain unsaved edits or outline expansion. Bound offscreen memory first.',
    ['AutomaticKeepAlive', 'KeepAlive'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '3. Mixed bookshelf · Share one scroll offset across section headings, recent reads and a cover grid. Start with fixed extents and visible rows only. Compare build counts, peak memory and page turns against GridView.builder.',
    [
      'CustomScrollView',
      'SliverList',
      'SliverGrid',
      'SliverToBoxAdapter',
      'SliverPadding',
    ],
    reviewed: true,
  );
  group(
    'Defer',
    'Use a flattened ListView for chapter outlines until a large nested library requires lazy expansion in a mixed viewport.',
    ['TreeSliver'],
    reviewed: true,
  );
  group(
    'Defer',
    'SearchAnchor covers recent choices and Autocomplete supports typed options after Done. Revisit when an app needs custom field and result builders.',
    ['RawAutocomplete'],
    reviewed: true,
  );
  group(
    'Defer',
    'Tapped suggestions select directly. Add a highlighted option if keyboard navigation or a suggestion preview needs one.',
    ['AutocompleteHighlightedOption'],
    reviewed: true,
  );
  group(
    'Defer',
    'Support reading goals and date filters once the app needs calendar entry. Start with a tap-based month grid.',
    ['CalendarDatePicker', 'DatePickerDialog', 'YearPicker'],
    reviewed: true,
  );
  group(
    'Later',
    'Add when an accessibility consumer can use labels, grouping and exclusion. Keep the metadata independent of paint.',
    ['Semantics', 'ExcludeSemantics', 'MergeSemantics'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '2. Modal focus · ModalBarrier blocks taps, but FocusNode.requestFocus can still activate covered controls. Guard explicit Focus descendants and test focus release on dismissal.',
    ['ExcludeFocus'],
    reviewed: true,
  );
  group(
    'Later',
    'Add keyboard navigation and focus boundaries when a desktop keyboard or hardware key path is available.',
    [
      'FocusTraversalGroup',
      'FocusTraversalOrder',
      'KeyboardListener',
      'Actions',
      'Shortcuts',
    ],
    reviewed: true,
  );
  group(
    'Defer',
    'Revisit for scans or comics. Measure image tile memory and partial refresh cost before adding pan and zoom. Existing anchored menus only need translation.',
    ['InteractiveViewer', 'Transform'],
    reviewed: true,
  );
  group(
    'Defer',
    'Useful if the reading app needs bookmarks with ranges or an adjustable chapter filter. Use two tap targets.',
    ['RangeSlider'],
    reviewed: true,
  );
  group(
    'Prioritize',
    '1. Build recovery · InkTree currently disposes the tree when a rebuild throws. Isolate failed widget builds, preserve siblings and log details. Keep renderer failures visible to developers.',
    ['ErrorWidget'],
    reviewed: true,
  );
  group(
    'Later',
    'Investigate only if profiling shows expensive repaint work beyond existing dirty rectangles.',
    ['RepaintBoundary'],
    reviewed: true,
  );
  group(
    'Later',
    'Introduce pointer events before drag selection or gesture arbitration. The current bridge supplies completed taps.',
    ['Listener', 'RawGestureDetector', 'TextSelectionGestureDetector'],
    reviewed: true,
  );
  group(
    'Skip',
    'These themes target controls already excluded from the Paperwhite plan.',
    [
      'BottomNavigationBarTheme',
      'CarouselViewTheme',
      'ElevatedButtonTheme',
      'FloatingActionButtonTheme',
    ],
    reviewed: true,
  );
  group(
    'Skip',
    'Use the existing DropdownMenu family instead of maintaining a second dropdown API.',
    ['DropdownButton', 'DropdownButtonFormField', 'DropdownMenuItem'],
    reviewed: true,
  );
  group(
    'Skip',
    'Pull-to-refresh and draggable sheets need continuous touch updates. Offer an explicit refresh action or the existing bottom sheet.',
    [
      'RefreshIndicator',
      'RefreshProgressIndicator',
      'DraggableScrollableSheet',
      'DraggableScrollableActuator',
    ],
    reviewed: true,
  );
  group(
    'Skip',
    'The current grayscale Image widget already accepts raw pixels. A second public wrapper would duplicate that path.',
    ['RawImage'],
    reviewed: true,
  );
  group(
    'Skip',
    'Use the existing orientation builder and screen metrics for the fixed Kindle display.',
    ['DeviceOrientationBuilder'],
    reviewed: true,
  );
  group(
    'Skip',
    'The framework already exposes MaterialApp and the Kindle launcher reads its title from package metadata.',
    ['WidgetsApp', 'Title'],
    reviewed: true,
  );
  group(
    'Skip',
    'The Paperwhite has no continuous frame scheduler to mute. Existing animation controllers can stop explicitly.',
    ['TickerMode'],
    reviewed: true,
  );
  group(
    'Skip',
    'Use direct grayscale artwork and ordinary clipping for this display. These effects have no current reading use case.',
    ['ClipRSuperellipse', 'ImageFiltered'],
    reviewed: true,
  );
  group(
    'Skip',
    'The existing on-screen keyboard has no spelling service to supply suggestions.',
    ['SpellCheckSuggestionsToolbar'],
    reviewed: true,
  );
  group(
    'Skip',
    'Use existing filled or outlined controls and icon actions. Extra expansion and drawer glyph wrappers have little value here.',
    ['ExpandIcon', 'EndDrawerButton'],
    reviewed: true,
  );
  group(
    'Skip',
    'Use the existing avatar slot or a cover thumbnail for reader profiles.',
    ['CircleAvatar', 'UserAccountsDrawerHeader'],
    reviewed: true,
  );
  group(
    'Skip',
    'A fixed desktop-style hover tooltip is a poor fit for touch input. Prefer visible labels and tap-open help.',
    ['RawTooltip', 'TooltipVisibility', 'Tooltip', 'TooltipTheme'],
    reviewed: true,
  );
  group(
    'Defer',
    'Use only after a precise pointer stream and text hit testing exist. Magnification should avoid continuous full-page repainting.',
    ['Magnifier', 'RawMagnifier', 'TextMagnifier'],
    reviewed: true,
  );
  group(
    'Defer',
    'Needs a touch stream with movement and cancellation. Current tap actions already support explicit delete and reorder commands.',
    [
      'Dismissible',
      'DragBoundary',
      'DragTarget',
      'Draggable',
      'LongPressDraggable',
      'ReorderableDelayedDragStartListener',
      'ReorderableDragStartListener',
      'ReorderableList',
      'ReorderableListView',
      'SliverReorderableList',
    ],
    reviewed: true,
  );
  group(
    'Defer',
    'Add only when the accessibility tree and a consumer are available.',
    [
      'BlockSemantics',
      'IndexedSemantics',
      'SemanticsDebugger',
      'SliverEnsureSemantics',
      'SliverSemantics',
    ],
    reviewed: true,
  );
  group(
    'Defer',
    'Build after keyboard events and basic actions are available.',
    [
      'ActionListener',
      'CallbackShortcuts',
      'DefaultTextEditingShortcuts',
      'ExcludeFocusTraversal',
      'FocusableActionDetector',
      'ShortcutRegistrar',
    ],
    reviewed: true,
  );
  group(
    'Defer',
    'A separate style layer pays off once multiple apps customize this control. Shared Theme currently covers text and icons.',
    [
      'ActionIconTheme',
      'AppBarTheme',
      'BadgeTheme',
      'BottomAppBarTheme',
      'ButtonBarTheme',
      'ButtonTheme',
      'CardTheme',
      'CheckboxTheme',
      'ChipTheme',
      'DataTableTheme',
      'DatePickerTheme',
      'DialogTheme',
      'DividerTheme',
      'DrawerTheme',
      'DropdownMenuTheme',
      'ExpansionTileTheme',
      'FilledButtonTheme',
      'IconButtonTheme',
      'InputDecorationTheme',
      'ListTileTheme',
      'MaterialBannerTheme',
      'MenuBarTheme',
      'MenuButtonTheme',
      'MenuTheme',
      'NavigationBarTheme',
      'NavigationDrawerTheme',
      'NavigationRailTheme',
      'OutlinedButtonTheme',
      'PopupMenuTheme',
      'ProgressIndicatorTheme',
      'RadioTheme',
      'ScrollbarTheme',
      'SearchBarTheme',
      'SearchViewTheme',
      'SegmentedButtonTheme',
      'SliderTheme',
      'SnackBarTheme',
      'SwitchTheme',
      'TabBarTheme',
      'TextButtonTheme',
      'TimePickerTheme',
      'ToggleButtonsTheme',
    ],
    reviewed: true,
  );
  group(
    'Defer',
    'Require an actual mixed-scroll layout or reusable viewport first. Current fixed rows, pages and grids cover the examples.',
    [
      'DecoratedSliver',
      'NestedScrollView',
      'NestedScrollViewViewport',
      'PinnedHeaderSliver',
      'RawScrollbar',
      'ScrollConfiguration',
      'ScrollNotificationObserver',
      'Scrollable',
      'ShrinkWrappingViewport',
      'SliverAppBar',
      'SliverConstrainedCrossAxis',
      'SliverCrossAxisExpanded',
      'SliverCrossAxisGroup',
      'SliverFillRemaining',
      'SliverFillViewport',
      'SliverFixedExtentList',
      'SliverIgnorePointer',
      'SliverLayoutBuilder',
      'SliverMainAxisGroup',
      'SliverOffstage',
      'SliverOpacity',
      'SliverOverlapAbsorber',
      'SliverOverlapInjector',
      'SliverPersistentHeader',
      'SliverPrototypeExtentList',
      'SliverSafeArea',
      'SliverVariedExtentList',
      'SliverVisibility',
      'TwoDimensionalScrollable',
      'Viewport',
    ],
    reviewed: true,
  );
  group(
    'Defer',
    'Only needed for advanced planners or recurring reminders. Start with a single date picker.',
    ['DateRangePickerDialog', 'InputDatePickerFormField', 'TimePickerDialog'],
    reviewed: true,
  );
  group(
    'Defer',
    'Consider for illustrated pages after measuring bitmap memory and redraw cost.',
    [
      'ClipOval',
      'ClipPath',
      'ClipRRect',
      'ColorFiltered',
      'Opacity',
      'SnapshotWidget',
      'GridPaper',
    ],
    reviewed: true,
  );
  group(
    'Defer',
    'Require an app that cannot express its layout with the existing flex, wrap, stack or constraints.',
    [
      'ConstraintsTransformBox',
      'CustomMultiChildLayout',
      'CustomSingleChildLayout',
      'Flow',
      'FractionalTranslation',
      'IgnoreBaseline',
      'IntrinsicHeight',
      'IntrinsicWidth',
      'LayoutId',
      'LimitedBox',
      'OverflowBox',
      'PreferredSize',
      'SizedOverflowBox',
      'UnconstrainedBox',
    ],
    reviewed: true,
  );
  group(
    'Defer',
    'Introduce for nested navigation or deep links after the current route stack proves limiting.',
    ['BackButtonListener', 'NavigatorPopHandler', 'Router'],
    reviewed: true,
  );
  group(
    'Defer',
    'Implement only if a second consumer needs the internal mechanism beyond current higher-level controls.',
    [
      'DrawerController',
      'Expansible',
      'LookupBoundary',
      'MetaData',
      'RawChip',
      'RawMenuAnchor',
      'RawMenuAnchorGroup',
      'RawRadio',
      'SharedAppData',
      'SizeChangedLayoutNotifier',
      'UnmanagedRestorationScope',
    ],
    reviewed: true,
  );
  group(
    'Defer',
    'Current cards, banners, icons and list controls cover the examples. Add variants for a demonstrated interaction or layout gap.',
    [
      'Banner',
      'CircularProgressIndicator',
      'ExpansionPanelList',
      'ImageIcon',
      'Material',
      'NavigationToolbar',
      'Placeholder',
      'TableRowInkWell',
    ],
    reviewed: true,
  );
  return result;
}
