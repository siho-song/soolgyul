# ONNX Runtime's native code finds its Java classes, constructors and fields
# by name. A release build that renames or drops them aborts the app at the
# bottle detector's first run (ClassNotFoundException: ai.onnxruntime.TensorInfo).
-keep class ai.onnxruntime.** { *; }
