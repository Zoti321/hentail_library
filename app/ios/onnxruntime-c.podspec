# The Microsoft NuGet package contains both device and simulator slices.
Pod::Spec.new do |s|
  s.name = 'onnxruntime-c'
  s.version = '1.15.1'
  s.summary = 'ONNX Runtime C API for the Dart OCR adapter'
  s.homepage = 'https://github.com/microsoft/onnxruntime'
  s.author = 'Microsoft'
  s.license = { :type => 'MIT', :file => 'LICENSE.txt' }
  s.platform = :ios, '13.0'
  s.source = {
    :http => 'https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/1.15.1/microsoft.ml.onnxruntime.1.15.1.nupkg',
    :type => :zip,
    :sha256 => 'da45c9bf6472637fc97eec243eac979cdc3456d0e4380ecfeffdeec75a627431'
  }
  s.vendored_frameworks = 'runtimes/ios/native/onnxruntime.xcframework'
  s.static_framework = true
  s.libraries = 'c++'
  s.weak_frameworks = 'CoreML'
  # DynamicLibrary.process() resolves this symbol without a native call site.
  s.user_target_xcconfig = { 'OTHER_LDFLAGS' => '$(inherited) -Wl,-u,_OrtGetApiBase' }
end
