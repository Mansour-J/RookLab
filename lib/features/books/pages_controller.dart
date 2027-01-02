import 'package:flutter/widgets.dart';
import 'package:rooklab/documents/diagram.dart';

/// What shows the pages of a book, and can move them.
abstract interface class MovingPages {
  void goTo(double place);

  /// Moves as little as is needed to see all of a [diagram].
  void show(Diagram diagram);

  /// By parts of the window. Downwards if [windows] is positive.
  void scrollBy(double windows);

  /// Makes everything larger, or smaller if [factor] is less than 1.
  void zoomBy(double factor);
}

/// Knows where the reader is in a book, and leads to other places in it.
///
/// A place is a page and the part of it that is above the window: 17.5 is the middle of page 17.
class PagesController extends ChangeNotifier {
  PagesController(this._place) : _inSight = (first: _place.floor(), last: _place.floor());

  double _place;
  double get place => _place;

  ({int first, int last}) _inSight;

  /// The pages that can be seen, if only a little of them.
  ({int first, int last}) get inSight => _inSight;

  MovingPages? _pages;

  void attach(MovingPages pages) => _pages = pages;

  void detach(MovingPages pages) {
    if (identical(_pages, pages)) _pages = null;
  }

  /// For what shows the pages, which tells where they are now.
  void onMoved(double place, {required int first, required int last}) {
    final inSight = (first: first, last: last);
    if (place == _place && inSight == _inSight) return;
    _place = place;
    _inSight = inSight;
    notifyListeners();
  }

  void goTo(double place) => _pages?.goTo(place);
  void show(Diagram diagram) => _pages?.show(diagram);
  void scrollBy(double windows) => _pages?.scrollBy(windows);
  void zoomBy(double factor) => _pages?.zoomBy(factor);

  /// The page that one is reading: the one that has most of the window.
  int get page =>
      _place % 1 > 0.6 && _inSight.last > _place.floor() ? _place.floor() + 1 : _place.floor();
}
