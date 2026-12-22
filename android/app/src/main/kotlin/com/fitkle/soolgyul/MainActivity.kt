package com.fitkle.soolgyul

import android.content.ComponentCallbacks2
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.RectF
import android.net.Uri
import android.provider.Settings
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.Text
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions
import com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.nio.channels.FileChannel
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt

/** The long side of the photo the label judge is shown and of a bottle cut out to be read, in pixels. */
private const val BOTTLE_PHOTO_SIDE = 640

class MainActivity : FlutterActivity() {
    private val debugScreenChannelName = "soolgyul/debug-screen"
    private val labelOcrChannelName = "soolgyul/label-ocr"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            debugScreenChannelName,
        ).setMethodCallHandler { call, result ->
            if (call.method != "getRequestedScreen") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val isDebugBuild = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
            val requestedDebugScreen = if (isDebugBuild) {
                intent.getIntExtra("screen", -1)
            } else {
                -1
            }
            result.success(requestedDebugScreen)
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            labelOcrChannelName,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "recognizeLines" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("missing_path", "A photo path is required.", null)
                    } else {
                        recognizeLabelLines(path, result)
                    }
                }
                "findBottles" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("missing_path", "A photo path is required.", null)
                    } else {
                        loadPictureModelAhead()
                        findBottles(path, result)
                    }
                }
                "readBottle" -> {
                    val path = call.argument<String>("path")
                    val box = boxOf(call)
                    if (path == null || box == null) {
                        result.error("missing_box", "A photo path and a box are required.", null)
                    } else {
                        readBottle(path, box, result)
                    }
                }
                "bottlePhoto", "scanPhoto" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("missing_path", "A photo path is required.", null)
                    } else {
                        jpegPhoto(path, boxOf(call), call.method == "scanPhoto", result)
                    }
                }
                "bottleVector" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("missing_path", "A photo path is required.", null)
                    } else {
                        bottleVector(path, boxOf(call), result)
                    }
                }
                "hasText" -> {
                    val luma = call.argument<ByteArray>("luma")
                    val width = call.argument<Int>("width")
                    val height = call.argument<Int>("height")
                    val rotation = call.argument<Int>("rotation") ?: 0
                    if (luma == null || width == null || height == null || luma.size < width * height) {
                        result.error("bad_frame", "A luma frame is required.", null)
                    } else {
                        loadPictureModelAhead()
                        frameHasText(luma, width, height, rotation, result)
                    }
                }
                "openAppSettings" -> {
                    startActivity(
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null),
                        ),
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /// One recognizer kept for the viewfinder frames; the photo path makes
    /// its own.
    private val frameRecognizer: TextRecognizer by lazy {
        TextRecognition.getClient(KoreanTextRecognizerOptions.Builder().build())
    }

    override fun onDestroy() {
        frameRecognizer.close()
        super.onDestroy()
    }

    /// Whether a grey viewfinder frame holds text. The grey bytes become a
    /// bitmap because ML Kit takes no bare luma plane.
    private fun frameHasText(
        luma: ByteArray,
        width: Int,
        height: Int,
        rotation: Int,
        result: MethodChannel.Result,
    ) {
        val pixels = IntArray(width * height)
        for (i in pixels.indices) {
            val grey = luma[i].toInt() and 0xFF
            pixels[i] = (0xFF shl 24) or (grey shl 16) or (grey shl 8) or grey
        }
        val bitmap = Bitmap.createBitmap(pixels, width, height, Bitmap.Config.ARGB_8888)
        frameRecognizer.process(InputImage.fromBitmap(bitmap, rotation))
            .addOnSuccessListener { text -> result.success(text.textBlocks.isNotEmpty()) }
            .addOnFailureListener { result.success(false) }
    }

    /// The bottle detector, made when first asked; `null` when its file
    /// cannot be opened or the runtime cannot be loaded on this phone, and
    /// photos are then read and sent whole.
    private val bottleDetector: BottleDetector? by lazy {
        try {
            val key = FlutterInjector.instance().flutterLoader()
                .getLookupKeyForAsset("assets/models/bottle_detector.onnx")
            BottleDetector(assets.open(key).use { it.readBytes() })
        } catch (error: Exception) {
            null
        } catch (error: LinkageError) {
            null
        }
    }

    /// Held while the picture model is loaded, looked up or let go.
    private val pictureModelLock = Any()
    private var loadedPictureModel: PictureModel? = null
    private var pictureModelFailed = false
    private val pictureModelLoading = AtomicBoolean(false)

    /// The picture model, loaded when first asked; `null` in an app built
    /// without its file and when the runtime cannot be loaded on this phone,
    /// and bottles are then found by their label's words alone. The file is
    /// kept unpacked in the app, so it is read where it lies.
    private fun pictureModel(): PictureModel? {
        synchronized(pictureModelLock) {
            if (loadedPictureModel == null && !pictureModelFailed) {
                loadedPictureModel = try {
                    assets.openFd("photo_model/$PICTURE_MODEL_NAME.onnx").use { file ->
                        FileInputStream(file.fileDescriptor).channel.use { channel ->
                            PictureModel(
                                channel.map(FileChannel.MapMode.READ_ONLY, file.startOffset, file.declaredLength),
                            )
                        }
                    }
                } catch (error: Exception) {
                    null
                } catch (error: LinkageError) {
                    null
                }
                pictureModelFailed = loadedPictureModel == null
            }
            return loadedPictureModel
        }
    }

    /// Starts loading the picture model when the camera opens or a photo
    /// comes in, so the first bottle does not wait for it.
    private fun loadPictureModelAhead() {
        if (loadedPictureModel != null || !pictureModelLoading.compareAndSet(false, true)) return
        thread {
            pictureModel()
            pictureModelLoading.set(false)
        }
    }

    /// Lets the picture model go once the app has left the screen: loaded it
    /// holds several hundred megabytes, and a phone short of memory closes
    /// the largest app behind first. It is loaded again when next asked.
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        if (level < ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) return
        thread {
            synchronized(pictureModelLock) {
                loadedPictureModel?.close()
                loadedPictureModel = null
            }
        }
    }

    /// Held while the last photo or its bottles are looked up or made.
    private val lastPhotoLock = Any()
    private var keptPath: String? = null
    private var keptPhoto: LabelPhoto? = null
    private var bottlesPath: String? = null
    private var bottlesFound: List<RectF>? = null

    /// The photo at [path]; `null` when it cannot be opened. The last one
    /// is kept, so its drinks are cut out of one opening rather than one
    /// each.
    private fun labelPhoto(path: String): LabelPhoto? {
        synchronized(lastPhotoLock) {
            if (path != keptPath || keptPhoto == null) {
                keptPhoto = LabelPhoto.open(path)
                keptPath = path
            }
            return keptPhoto
        }
    }

    /// What the detector finds in the photo at [path]; `null` when the photo
    /// cannot be opened or the detector cannot be run. The last photo's are
    /// kept: the label camera asks for a photo's bottles and then for its
    /// bottle photo, and the detector looks at it once.
    private fun bottlesIn(path: String): List<RectF>? {
        synchronized(lastPhotoLock) {
            if (path != bottlesPath || bottlesFound == null) {
                bottlesFound = labelPhoto(path)?.let { photo -> bottleDetector?.detect(photo) }
                bottlesPath = path
            }
            return bottlesFound
        }
    }

    /// The box a call names (`left`, `top`, `right`, `bottom`, fractions of
    /// the photo from its top left); `null` when it names none.
    private fun boxOf(call: MethodCall): RectF? {
        val left = call.argument<Double>("left") ?: return null
        val top = call.argument<Double>("top") ?: return null
        val right = call.argument<Double>("right") ?: return null
        val bottom = call.argument<Double>("bottom") ?: return null
        return RectF(left.toFloat(), top.toFloat(), right.toFloat(), bottom.toFloat())
    }

    /// The part of [photo] that [box] names in fractions of it, kept inside
    /// the photo and scaled down to [longSide] pixels on its long side; a
    /// smaller part is scaled up to it only when [enlarged].
    private fun cutOut(photo: LabelPhoto, box: RectF, longSide: Int, enlarged: Boolean): Bitmap {
        val left = floor(box.left.coerceIn(0f, 1f) * photo.width).toInt().coerceAtMost(photo.width - 1)
        val top = floor(box.top.coerceIn(0f, 1f) * photo.height).toInt().coerceAtMost(photo.height - 1)
        val right = ceil(box.right.coerceIn(0f, 1f) * photo.width).toInt().coerceIn(left + 1, photo.width)
        val bottom = ceil(box.bottom.coerceIn(0f, 1f) * photo.height).toInt().coerceIn(top + 1, photo.height)
        val cutLongSide = maxOf(right - left, bottom - top)
        val scale = (if (enlarged) longSide else minOf(longSide, cutLongSide)).toFloat() / cutLongSide
        return photo.part(
            left,
            top,
            right,
            bottom,
            ((right - left) * scale).roundToInt().coerceAtLeast(1),
            ((bottom - top) * scale).roundToInt().coerceAtLeast(1),
        )
    }

    /// Finds the bottles, boxes and tubes in a photo of several drinks, as
    /// fractions of its width and height from the top left. Fewer than two
    /// found leave nothing to cut, and the photo is read whole instead
    /// ([recognizeLabelLines]). The photo opened is kept for [readBottle],
    /// which is asked about it next.
    private fun findBottles(path: String, result: MethodChannel.Result) {
        thread {
            val boxes = try {
                bottlesIn(path)
            } catch (error: Exception) {
                null
            } catch (error: OutOfMemoryError) {
                null
            }
            runOnUiThread {
                if (boxes == null) {
                    result.error("detection_failed", null, null)
                } else {
                    result.success(
                        if (boxes.size < 2) {
                            emptyList()
                        } else {
                            boxes.map { box ->
                                mapOf(
                                    "left" to box.left.toDouble(),
                                    "top" to box.top.toDouble(),
                                    "right" to box.right.toDouble(),
                                    "bottom" to box.bottom.toDouble(),
                                )
                            }
                        },
                    )
                }
            }
        }
    }

    /// Reads one drink of a photo by itself: the detector's [box] with a 5%
    /// margin, cut out of the photo at full size and scaled to 640 px on its
    /// long side. Cutting from the full photo keeps the small labels of a
    /// shelf readable. At 640 px the name still reads, and the small print
    /// of a label or a gift box, which a larger cut-out spends most of its
    /// time on, does not.
    private fun readBottle(path: String, box: RectF, result: MethodChannel.Result) {
        thread {
            val cut = try {
                labelPhoto(path)?.let { photo ->
                    val marginX = 0.05f * box.width()
                    val marginY = 0.05f * box.height()
                    cutOut(
                        photo,
                        RectF(box.left - marginX, box.top - marginY, box.right + marginX, box.bottom + marginY),
                        BOTTLE_PHOTO_SIDE,
                        enlarged = true,
                    )
                }
            } catch (error: Exception) {
                null
            } catch (error: OutOfMemoryError) {
                null
            }
            runOnUiThread {
                if (cut == null) {
                    result.error("recognition_failed", null, null)
                } else {
                    readLines(InputImage.fromBitmap(cut, 0), result)
                }
            }
        }
    }

    /// Held while the last bottle piece is looked up or made.
    private val pieceLock = Any()
    private var pieceKey: String? = null
    private var piece: Bitmap? = null

    /// The one bottle of a photo as the server is shown it: [box], or with
    /// none given the largest thing the detector finds, cut out of the photo
    /// with a margin of 2% of the photo; the whole photo when the detector
    /// finds nothing. At most 640 px on its long side, the size the judge
    /// was measured at: larger costs more and finds no more. The last one is
    /// kept: its photo and its numbers are asked for one after the other.
    private fun bottlePiece(path: String, box: RectF?): Bitmap? {
        val key = "$path ${box ?: "largest"}"
        synchronized(pieceLock) {
            if (key != pieceKey || piece == null) {
                val photo = labelPhoto(path) ?: return null
                val bottle = box ?: bottlesIn(path)?.maxByOrNull { it.width() * it.height() }
                val margin = 0.02f
                piece = cutOut(
                    photo,
                    if (bottle == null) {
                        RectF(0f, 0f, 1f, 1f)
                    } else {
                        RectF(bottle.left - margin, bottle.top - margin, bottle.right + margin, bottle.bottom + margin)
                    },
                    BOTTLE_PHOTO_SIDE,
                    enlarged = false,
                )
                pieceKey = key
            }
            return piece
        }
    }

    // Draw a fresh JPEG, without the original file metadata. The full
    // frame is only requested for a scan the member chose to share.
    private fun jpegPhoto(path: String, box: RectF?, fullFrame: Boolean, result: MethodChannel.Result) {
        thread {
            val jpeg = try {
                val piece = if (fullFrame) {
                    labelPhoto(path)?.let { cutOut(it, RectF(0f, 0f, 1f, 1f), 1280, enlarged = false) }
                } else {
                    bottlePiece(path, box)
                }
                piece?.let {
                    ByteArrayOutputStream().also { out ->
                        it.compress(Bitmap.CompressFormat.JPEG, 80, out)
                    }.toByteArray()
                }
            } catch (error: Exception) {
                null
            } catch (error: OutOfMemoryError) {
                null
            }
            runOnUiThread {
                if (jpeg == null) {
                    result.error("photo_failed", null, null)
                } else {
                    result.success(jpeg)
                }
            }
        }
    }

    /// The one bottle of a photo ([bottlePiece]) as the picture model read
    /// it, for the server's picture search: the model's name and its 768
    /// numbers. `null` in an app built without the model and when it could
    /// not be run; the bottle is then found by its words alone.
    private fun bottleVector(path: String, box: RectF?, result: MethodChannel.Result) {
        thread {
            val values = try {
                pictureModel()?.let { model -> bottlePiece(path, box)?.let(model::vector) }
            } catch (error: Exception) {
                null
            } catch (error: OutOfMemoryError) {
                null
            }
            runOnUiThread {
                result.success(values?.let { mapOf("model" to PICTURE_MODEL_NAME, "values" to it) })
            }
        }
    }

    /// Reads the label on the device with the ML Kit Korean and Japanese
    /// models (both also read Latin script), Korean lines first, each line
    /// with where it sits in the photo. Reading sends nothing anywhere.
    private fun recognizeLabelLines(path: String, result: MethodChannel.Result) {
        val image = try {
            InputImage.fromFilePath(this, Uri.fromFile(File(path)))
        } catch (error: Exception) {
            result.error("unreadable_photo", error.message, null)
            return
        }
        readLines(image, result)
    }

    /// The lines of [image], a photo or a bottle cut out of one, as the
    /// label channel answers them.
    private fun readLines(image: InputImage, result: MethodChannel.Result) {
        // The boxes are measured on the upright photo.
        val turned = image.rotationDegrees % 180 != 0
        val width = (if (turned) image.height else image.width).toDouble()
        val height = (if (turned) image.width else image.height).toDouble()
        fun channelLines(text: Text): List<Map<String, Any>> =
            text.textBlocks.flatMap { block -> block.lines }.mapNotNull { line ->
                val box = line.boundingBox ?: return@mapNotNull null
                mapOf(
                    "text" to line.text,
                    "left" to box.left / width,
                    "top" to box.top / height,
                    "width" to box.width() / width,
                    "height" to box.height() / height,
                    "confidence" to line.confidence.toDouble(),
                )
            }
        val korean = TextRecognition.getClient(KoreanTextRecognizerOptions.Builder().build())
        val japanese = TextRecognition.getClient(JapaneseTextRecognizerOptions.Builder().build())
        korean.process(image)
            .continueWithTask { koreanTask ->
                val koreanLines = channelLines(koreanTask.result)
                japanese.process(image).continueWith { japaneseTask ->
                    koreanLines + channelLines(japaneseTask.result)
                }
            }
            .addOnSuccessListener { lines -> result.success(lines) }
            .addOnFailureListener { error ->
                result.error("recognition_failed", error.message, null)
            }
            .addOnCompleteListener {
                korean.close()
                japanese.close()
            }
    }
}
