package app.homeward.features.safetymap

import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.drawable.BitmapDrawable

// Draws "you" on the real street map, as on the website: a flat green circle with a white edge and a white dot.
// Returned as an image so the map can pin it on her position.
object YouPin {
    fun make(resources: Resources): BitmapDrawable {
        val d = resources.displayMetrics.density
        val size = (26 * d).toInt()
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val white = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFFFFFFF.toInt() }
        c.drawCircle(size / 2f, size / 2f, size / 2f, white)
        c.drawCircle(size / 2f, size / 2f, size / 2f - 3 * d, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFF22A06B.toInt() }) // HomewardColors.Green
        c.drawCircle(size / 2f, size / 2f, 3.5f * d, white)
        return BitmapDrawable(resources, bmp)
    }
}
