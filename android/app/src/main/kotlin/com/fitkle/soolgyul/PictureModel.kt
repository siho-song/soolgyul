package com.fitkle.soolgyul

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.graphics.Bitmap
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * The picture model's name, as the server names the model its catalog photos
 * were read with (CATALOG_PHOTO_MODEL in
 * supabase/functions/_shared/label_find/photo_alike.ts).
 */
const val PICTURE_MODEL_NAME = "siglip2-base-patch16-224"

/** The side of the square the picture model looks at, in pixels. */
private const val PICTURE_SIDE = 224

/**
 * The picture model (SigLIP 2 base, patch 16, 224 px, its image half): a
 * bottle's photo in, 768 numbers out, which the server compares with the
 * same model's numbers of every catalog photo. The file holds the iPhone
 * model's weights (tools/catalog/picture_model_onnx.py makes it from that
 * model) and a photo is prepared as the iPhone prepares it
 * (ios/Runner/PhotoVector.swift), so a bottle is found alike on both phones.
 */
class PictureModel(model: ByteBuffer) {
    private val environment = OrtEnvironment.getEnvironment()
    private val session = environment.createSession(model, OrtSession.SessionOptions())

    /**
     * [photo] as the model reads it: 768 numbers of length one, four bytes
     * each, low byte first. `null` when the model could not be run.
     */
    @Synchronized
    fun vector(photo: Bitmap): ByteArray? {
        val width = photo.width
        val height = photo.height
        val pixels = IntArray(width * height)
        photo.getPixels(pixels, 0, width, 0, 0, width, height)
        val rgb = ByteArray(width * height * 3)
        for (index in pixels.indices) {
            val pixel = pixels[index]
            rgb[index * 3] = (pixel shr 16).toByte()
            rgb[index * 3 + 1] = (pixel shr 8).toByte()
            rgb[index * 3 + 2] = pixel.toByte()
        }
        val numbers = try {
            OnnxTensor.createTensor(
                environment,
                FloatBuffer.wrap(pictureModelInput(rgb, width, height)),
                longArrayOf(1, 3, PICTURE_SIDE.toLong(), PICTURE_SIDE.toLong()),
            ).use { input ->
                session.run(mapOf("pixels" to input)).use { outputs ->
                    val answer = (outputs.get(0) as OnnxTensor).floatBuffer
                    FloatArray(answer.remaining()).also { answer.get(it) }
                }
            }
        } catch (error: Exception) {
            return null
        }
        var squares = 0f
        for (number in numbers) squares += number * number
        val length = sqrt(squares)
        if (!(length > 0f) || length.isInfinite()) return null
        val bytes = ByteBuffer.allocate(numbers.size * 4).order(ByteOrder.LITTLE_ENDIAN)
        for (number in numbers) bytes.putFloat(number / length)
        return bytes.array()
    }

    /** Gives back the memory the model holds; it reads no photo afterwards. */
    @Synchronized
    fun close() {
        session.close()
    }
}

/**
 * [rgb], a photo [width] x [height] at three bytes a pixel, squashed to the
 * model's square and laid out as it takes them: the red, green and blue
 * planes, each value from -1 to 1. The squash is Pillow's bilinear resize,
 * which the catalog's photos were squashed with: a pixel made from several
 * weighs them by a triangle as wide as the shrink, and the height is shrunk
 * first when it shrinks by more than twice what the width does.
 */
fun pictureModelInput(rgb: ByteArray, width: Int, height: Int): FloatArray {
    val downFirst = height > PICTURE_SIDE && height - PICTURE_SIDE > 2 * (width - PICTURE_SIDE)
    val square = if (downFirst) {
        resizedAcross(resizedDown(rgb, width, height), width, PICTURE_SIDE)
    } else {
        resizedDown(resizedAcross(rgb, width, height), PICTURE_SIDE, height)
    }
    val plane = PICTURE_SIDE * PICTURE_SIDE
    val input = FloatArray(3 * plane)
    for (pixel in 0 until plane) {
        input[pixel] = (square[pixel * 3].toInt() and 0xFF) / 127.5f - 1f
        input[plane + pixel] = (square[pixel * 3 + 1].toInt() and 0xFF) / 127.5f - 1f
        input[2 * plane + pixel] = (square[pixel * 3 + 2].toInt() and 0xFF) / 127.5f - 1f
    }
    return input
}

/** The pixels one made pixel comes from: the first of them and each one's weight. */
private class Weighed(val first: Int, val weights: FloatArray)

/** [rgb], [width] x [height] at three bytes a pixel, with every row made the model's width. */
private fun resizedAcross(rgb: ByteArray, width: Int, height: Int): ByteArray {
    val made = resizeWeights(width, PICTURE_SIDE)
    val out = ByteArray(height * PICTURE_SIDE * 3)
    for (x in 0 until PICTURE_SIDE) {
        val weights = made[x].weights
        for (y in 0 until height) {
            val start = (y * width + made[x].first) * 3
            for (channel in 0 until 3) {
                var sum = 0f
                for (step in weights.indices) {
                    sum += weights[step] * (rgb[start + step * 3 + channel].toInt() and 0xFF)
                }
                out[(y * PICTURE_SIDE + x) * 3 + channel] = rounded(sum)
            }
        }
    }
    return out
}

/** [rgb], [width] x [height] at three bytes a pixel, with every column made the model's height. */
private fun resizedDown(rgb: ByteArray, width: Int, height: Int): ByteArray {
    val made = resizeWeights(height, PICTURE_SIDE)
    val row = width * 3
    val out = ByteArray(PICTURE_SIDE * row)
    for (y in 0 until PICTURE_SIDE) {
        val weights = made[y].weights
        val start = made[y].first * row
        // A row's bytes are weighed alike, whichever colour each holds.
        for (byte in 0 until row) {
            var sum = 0f
            for (step in weights.indices) {
                sum += weights[step] * (rgb[start + step * row + byte].toInt() and 0xFF)
            }
            out[y * row + byte] = rounded(sum)
        }
    }
    return out
}

/** [sum] as a colour byte: the nearest whole number from 0 to 255. */
private fun rounded(sum: Float): Byte = (sum + 0.5f).toInt().coerceIn(0, 255).toByte()

/**
 * For each of [outSize] pixels made from a line of [inSize]: the pixels it
 * is made from, as Pillow's bilinear resize weighs them.
 */
private fun resizeWeights(inSize: Int, outSize: Int): List<Weighed> {
    val scale = inSize.toDouble() / outSize
    val reach = max(scale, 1.0)
    return (0 until outSize).map { out ->
        val center = (out + 0.5) * scale
        val first = max(0, (center - reach + 0.5).toInt())
        val last = min(inSize, (center + reach + 0.5).toInt())
        val weights = DoubleArray(last - first) { max(0.0, 1 - abs((first + it - center + 0.5) / reach)) }
        val total = weights.sum()
        Weighed(first, FloatArray(weights.size) { (if (total == 0.0) weights[it] else weights[it] / total).toFloat() })
    }
}
