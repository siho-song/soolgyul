package com.fitkle.soolgyul

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface

/** The longest side a photo is kept at: a 16-megapixel photo whole. */
private const val KEPT_PHOTO_SIDE = 4800

/**
 * A label photo as its file holds it, with the quarter turns clockwise that
 * set it upright. Its parts are asked for in the upright photo's pixels. A
 * part is cut out and scaled as the file holds it and turned last, small:
 * turning a 12-megapixel photo whole takes several times as long as finding
 * its bottles.
 */
class LabelPhoto private constructor(private val pixels: Bitmap, private val quarterTurns: Int) {
    /** The upright photo's width in pixels. */
    val width: Int get() = if (quarterTurns % 2 == 0) pixels.width else pixels.height

    /** The upright photo's height in pixels. */
    val height: Int get() = if (quarterTurns % 2 == 0) pixels.height else pixels.width

    /**
     * The part of the upright photo from ([left], [top]) to before
     * ([right], [bottom]), upright and scaled to [toWidth] x [toHeight]
     * pixels. It is never recycled: the whole of a small upright photo
     * comes back as the photo kept.
     */
    fun part(left: Int, top: Int, right: Int, bottom: Int, toWidth: Int, toHeight: Int): Bitmap {
        // Where the file holds that part.
        val cut = when (quarterTurns) {
            1 -> Bitmap.createBitmap(pixels, top, width - right, bottom - top, right - left)
            2 -> Bitmap.createBitmap(pixels, width - right, height - bottom, right - left, bottom - top)
            3 -> Bitmap.createBitmap(pixels, height - bottom, left, bottom - top, right - left)
            else -> Bitmap.createBitmap(pixels, left, top, right - left, bottom - top)
        }
        val sideways = quarterTurns % 2 != 0
        val scaled = scaledTo(cut, if (sideways) toHeight else toWidth, if (sideways) toWidth else toHeight)
        if (quarterTurns == 0) return scaled
        val turn = Matrix().apply { postRotate(90f * quarterTurns) }
        return Bitmap.createBitmap(scaled, 0, 0, scaled.width, scaled.height, turn, false)
    }

    companion object {
        /**
         * The photo at [path]; `null` when it cannot be opened. One longer
         * than 4800 px is halved as it is opened.
         */
        fun open(path: String): LabelPhoto? {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, bounds)
            var sample = 1
            while (maxOf(bounds.outWidth, bounds.outHeight) / sample > KEPT_PHOTO_SIDE) sample *= 2
            val pixels = BitmapFactory.decodeFile(
                path,
                BitmapFactory.Options().apply { inSampleSize = sample },
            ) ?: return null
            val quarterTurns = when (
                ExifInterface(path).getAttributeInt(
                    ExifInterface.TAG_ORIENTATION,
                    ExifInterface.ORIENTATION_NORMAL,
                )
            ) {
                ExifInterface.ORIENTATION_ROTATE_90 -> 1
                ExifInterface.ORIENTATION_ROTATE_180 -> 2
                ExifInterface.ORIENTATION_ROTATE_270 -> 3
                else -> 0
            }
            return LabelPhoto(pixels, quarterTurns)
        }
    }
}

/**
 * [photo] scaled to [width] x [height] pixels. A large photo is halved
 * first, each pixel the mean of four, so the last step never skips pixels:
 * skipped pixels speckle a label's small print, and the detector and the
 * text reading both read the speckle.
 */
private fun scaledTo(photo: Bitmap, width: Int, height: Int): Bitmap {
    var drawn = photo
    while (drawn.width >= 2 * width && drawn.height >= 2 * height) {
        drawn = Bitmap.createScaledBitmap(drawn, drawn.width / 2, drawn.height / 2, true)
    }
    return Bitmap.createScaledBitmap(drawn, width, height, true)
}
