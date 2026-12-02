// Older system WebViews (for example Chrome 88) lack these APIs, which RoomKit calls when entering a class.
import 'core-js/actual/array/at';
import 'core-js/actual/array/find-last';
import 'core-js/actual/array/find-last-index';
import 'core-js/actual/array/to-reversed';
import 'core-js/actual/array/to-sorted';
import 'core-js/actual/array/to-spliced';
import 'core-js/actual/array/with';
import 'core-js/actual/object/has-own';
import 'core-js/actual/string/at';
import 'core-js/actual/string/replace-all';
import 'core-js/actual/structured-clone';
// Container queries and cqw/cqh units (Chrome 105+) drive the landscape layouts. The polyfill only reads
// inline <style> sheets under file://, so the build inlines the CSS into index.html.
import 'container-query-polyfill';

if (typeof AbortSignal !== 'undefined' && typeof AbortSignal.prototype.throwIfAborted !== 'function') {
  AbortSignal.prototype.throwIfAborted = function throwIfAborted(this: AbortSignal) {
    if (this.aborted) {
      throw this.reason ?? new DOMException('The operation was aborted.', 'AbortError');
    }
  };
}
