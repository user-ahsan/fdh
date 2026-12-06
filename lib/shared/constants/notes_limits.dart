// Notes limits, one place for every notes field in the app.
//
// Notes are capped at 500 characters. The cap is enforced in the field
// itself and shown to the user as a counter, so text is never silently
// dropped: the user sees the limit before they hit it, and the save
// path rejects anything longer with a visible message.
library;

class NotesLimits {
  NotesLimits._();

  static const int maxLength = 500;

  static String limitMessage = 'Notes are limited to $maxLength characters';

  static String counterText(int length) => '$length/$maxLength';

  static bool isTooLong(String text) => text.length > maxLength;

  static String? validate(String? text) {
    if (text != null && text.length > maxLength) {
      return 'Notes must be $maxLength characters or fewer';
    }
    return null;
  }
}
