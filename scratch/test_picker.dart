import 'package:file_picker/file_picker.dart';

void main() {
  try {
    print("FilePicker: ${FilePicker.toString()}");
    print("Platform: ${FilePicker.platform.runtimeType}");
  } catch (e) {
    print("Error inspecting FilePicker: $e");
  }
}
