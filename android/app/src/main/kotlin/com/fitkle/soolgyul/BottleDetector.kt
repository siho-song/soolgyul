package com.fitkle.soolgyul

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.graphics.RectF
import java.nio.FloatBuffer
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** The side of the square the detector looks at, in pixels. */
private const val DETECTOR_SIDE = 640

/** The kinds of thing the detector names: bottle, box, tube. */
private const val DETECTOR_KINDS = 3

/** A thing found and how sure the detector is of it. */
private class Scored(val box: RectF, val score: Float)

/**
 * The bottle detector (D-FINE nano, assets/models/bottle_detector.onnx): a
 * 640 x 640 RGB photo in, 300 boxes with a score per kind out. The file and
 * the rules are the iPhone's (ios/Runner/AppDelegate.swift), so a photo
 * finds the same bottles on both phones.
 */
class BottleDetector(model: ByteArray) {
    private val environment = OrtEnvironment.getEnvironment()
    private val session = environment.createSession(model, OrtSession.SessionOptions())

    /**
     * The objects [photo] shows, as fractions of the upright photo's width
     * and height from the top left: those scored 0.65 or more, one box per
     * object whatever kind it was called, and none shorter than 0.4 of the
     * tallest. Seven or more make a crowded photo, where a bottle is too
     * small to be sure of: its four quarters are looked at too, for the
     * bottles the whole photo missed. `null` when the detector could not be
     * run.
     */
    @Synchronized
    fun detect(photo: LabelPhoto): List<RectF>? {
        val whole = scored(photo, 0, 0, photo.width, photo.height) ?: return null
        val kept = mutableListOf<RectF>()
        for (candidate in whole) {
            if (kept.all { sharedPart(it, candidate.box) < 0.7f }) kept.add(candidate.box)
        }
        val first = withoutShort(kept)
        if (first.size < 7) return first
        val quarters = scoredInQuarters(photo) ?: return first
        // A quarter adds bottles, never a thing bigger than the bottles: one
        // large wrong box would make every real one short.
        val tallest = first.maxOf { it.height() }
        val pool = (whole + quarters.filter { it.box.height() <= 1.2f * tallest })
            .sortedByDescending { it.score }
        val merged = mutableListOf<RectF>()
        for (candidate in pool) {
            if (merged.all {
                    sharedPart(it, candidate.box) < 0.5f && coveredPart(it, candidate.box) < 0.7f
                }
            ) {
                merged.add(candidate.box)
            }
        }
        return withoutShort(merged)
    }

    private fun withoutShort(boxes: List<RectF>): List<RectF> {
        val tallest = boxes.maxOfOrNull { it.height() } ?: 0f
        return boxes.filter { it.height() >= 0.4f * tallest }
    }

    /**
     * The boxes of the four overlapping quarters of [photo], each 55% of its
     * width and height, as fractions of the whole photo. A box touching a
     * cut edge inside the photo is a cut bottle and is left out: the
     * neighbouring quarter shows it whole.
     */
    private fun scoredInQuarters(photo: LabelPhoto): List<Scored>? {
        val width = photo.width
        val height = photo.height
        val w = (width * 0.55f).roundToInt()
        val h = (height * 0.55f).roundToInt()
        val found = mutableListOf<Scored>()
        for ((x, y) in listOf(0 to 0, width - w to 0, 0 to height - h, width - w to height - h)) {
            val boxes = scored(photo, x, y, x + w, y + h) ?: return null
            for (one in boxes) {
                val box = one.box
                val cutAcross = if (x > 0) box.left < 0.02f else box.right > 0.98f
                val cutDown = if (y > 0) box.top < 0.02f else box.bottom > 0.98f
                if (cutAcross || cutDown) continue
                found.add(
                    Scored(
                        RectF(
                            (x + box.left * w) / width,
                            (y + box.top * h) / height,
                            (x + box.right * w) / width,
                            (y + box.bottom * h) / height,
                        ),
                        one.score,
                    ),
                )
            }
        }
        return found
    }

    /**
     * Every box scored 0.65 or more in the part of [photo] from ([left],
     * [top]) to before ([right], [bottom]), surest first, as fractions of
     * that part's width and height from its top left. The detector is shown
     * the part squashed to its square.
     */
    private fun scored(photo: LabelPhoto, left: Int, top: Int, right: Int, bottom: Int): List<Scored>? {
        val square = photo.part(left, top, right, bottom, DETECTOR_SIDE, DETECTOR_SIDE)
        val plane = DETECTOR_SIDE * DETECTOR_SIDE
        val pixels = IntArray(plane)
        square.getPixels(pixels, 0, DETECTOR_SIDE, 0, 0, DETECTOR_SIDE, DETECTOR_SIDE)
        val values = FloatArray(3 * plane)
        for (index in 0 until plane) {
            val pixel = pixels[index]
            values[index] = ((pixel shr 16) and 0xFF) / 255f
            values[plane + index] = ((pixel shr 8) and 0xFF) / 255f
            values[2 * plane + index] = (pixel and 0xFF) / 255f
        }
        return try {
            OnnxTensor.createTensor(
                environment,
                FloatBuffer.wrap(values),
                longArrayOf(1, 3, DETECTOR_SIDE.toLong(), DETECTOR_SIDE.toLong()),
            ).use { input ->
                session.run(mapOf("pixel_values" to input), setOf("logits", "pred_boxes")).use { outputs ->
                    val logits = (outputs.get("logits").get() as OnnxTensor).floatBuffer
                    val boxes = (outputs.get("pred_boxes").get() as OnnxTensor).floatBuffer
                    val found = mutableListOf<Scored>()
                    for (query in 0 until boxes.remaining() / 4) {
                        for (kind in 0 until DETECTOR_KINDS) {
                            val score = 1f / (1f + exp(-logits.get(query * DETECTOR_KINDS + kind)))
                            if (score < 0.65f) continue
                            val cx = boxes.get(query * 4)
                            val cy = boxes.get(query * 4 + 1)
                            val w = boxes.get(query * 4 + 2)
                            val h = boxes.get(query * 4 + 3)
                            found.add(Scored(RectF(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2), score))
                        }
                    }
                    found.sortedByDescending { it.score }
                }
            }
        } catch (error: Exception) {
            null
        }
    }
}

/** How much of the two boxes together they share (intersection over union). */
private fun sharedPart(a: RectF, b: RectF): Float {
    val overlap = overlapOf(a, b)
    if (overlap == 0f) return 0f
    return overlap / (a.width() * a.height() + b.width() * b.height() - overlap)
}

/** How much of the smaller box the other covers. */
private fun coveredPart(a: RectF, b: RectF): Float {
    val overlap = overlapOf(a, b)
    if (overlap == 0f) return 0f
    return overlap / min(a.width() * a.height(), b.width() * b.height())
}

private fun overlapOf(a: RectF, b: RectF): Float {
    val width = min(a.right, b.right) - max(a.left, b.left)
    val height = min(a.bottom, b.bottom) - max(a.top, b.top)
    return if (width <= 0f || height <= 0f) 0f else width * height
}
