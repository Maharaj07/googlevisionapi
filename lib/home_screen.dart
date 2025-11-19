import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String kVisionApiKey = 'AIzaSyAdoNHBL4uGU3eX_P6VTgTJ3z3r9p-4fbE';
  File? _imageFile;
  String result = '';
  bool? loading;
  bool apiLodaing = false;
  final ImagePicker _picker = ImagePicker();

  Future<void> pickImageFromCamera() async {
    try {
      final XFile? photo = await _picker.pickImage(source: ImageSource.camera);
      if (photo == null) return;
      setState(() {
        result='';
        _imageFile = File(photo.path);
      }); 
      await _imageFile!.readAsBytes();
    } catch (e) {
      debugPrint('Image pick error: $e');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not take photo: $e')));
    }
  }

  String encodeImageToBase64(File imageFile) {
    final bytes = imageFile.readAsBytesSync();
    return base64Encode(bytes);
  }

  Future<void> scanWithVisionApi() async {
    if (_imageFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please capture an image first.')),
      );
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      setState(() {
        apiLodaing = true;
      });
      final base64Image = encodeImageToBase64(_imageFile!);
      final url = Uri.parse(
        'https://vision.googleapis.com/v1/images:annotate?key=$kVisionApiKey',
      );

      final requestBody = {
        "requests": [
          {
            "image": {"content": base64Image},
            "features": [
              {"type": "TEXT_DETECTION", "maxResults": 50},
            ],
          },
        ],
      };

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(requestBody),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Vision API returned ${response.statusCode}: ${response.body}',
        );
      }

      final Map<String, dynamic> jsonResp = jsonDecode(response.body);

      final responses = jsonResp['responses'] as List<dynamic>?;

      if (responses == null || responses.isEmpty) {
        throw Exception('Empty Vision response');
      }

      final firstResp = responses[0] as Map<String, dynamic>;

      final textAnnotation = firstResp['textAnnotations'] as List<dynamic>?;
      setState(() {
        apiLodaing = false;
      });
    } catch (e) {
      debugPrint("Vision error: $e");

      String errorMessage = "Something went wrong";

      // Check if it's an HTTP error with a response
      if (e is http.Response) {
        try {
          final Map<String, dynamic> err = jsonDecode(e.body);
          if (err["error"] != null) {
            errorMessage =
                "${err['error']['code']} - ${err['error']['message']}";
          }
        } catch (_) {
          errorMessage = "Failed to parse error response";
        }
      } else if (e is FormatException) {
        errorMessage = "Invalid JSON format from API";
      } else if (e is SocketException) {
        errorMessage = "Network error: ${e.message}";
      } else {
        errorMessage = e.toString();
      }

      // Display the error

      result = errorMessage;

      setState(() {
        apiLodaing = false;
      });
    } finally {
      setState(() {
        loading = false;
        apiLodaing = false;
      });
    }
  }

  Future<ui.Image> _loadUiImage(File imageFile) async {
    final bytes = await imageFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Google Vision API"), centerTitle: true),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        // mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Center(
            child: ElevatedButton(
              onPressed: pickImageFromCamera,
              child: Text("Capture the Image"),
            ),
          ),
          SizedBox(height: 10),
          Center(
            child: apiLodaing
                ? CircularProgressIndicator()
                : ElevatedButton(
                    onPressed: scanWithVisionApi,
                    child: Text("Scan the Vision"),
                  ),
          ),
          Flexible(child: Text(result)),
          Flexible(
            flex: 2,
            child: Container(
              color: Colors.black12,
              child: buildImageWithBoxes(),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildImageWithBoxes() {
    if (_imageFile == null) {
      return const Center(child: Text('No image chosen'));
    }

    // Show image in a fitted box and overlay with CustomPaint that scales boxes
    return LayoutBuilder(
      builder: (context, constraints) {
        return FutureBuilder<ui.Image>(
          future: _loadUiImage(_imageFile!),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final uiImage = snapshot.data!;
            final widgetWidth = constraints.maxWidth;
            final widgetHeight = constraints.maxHeight;

            // Determine how the image will be fitted inside the box (fit: contain)
            final imageRatio = uiImage.width / uiImage.height;
            final boxRatio = widgetWidth / widgetHeight;

            double displayW, displayH;
            if (imageRatio > boxRatio) {
              // image is wider than box
              displayW = widgetWidth;
              displayH = widgetWidth / imageRatio;
            } else {
              displayH = widgetHeight;
              displayW = widgetHeight * imageRatio;
            }

            return Center(
              child: SizedBox(
                width: displayW,
                height: displayH,
                child: Image.file(_imageFile!, fit: BoxFit.contain),
              ),
            );
          },
        );
      },
    );
  }
}
