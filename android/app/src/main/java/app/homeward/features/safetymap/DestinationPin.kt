package app.homeward.features.safetymap

import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.drawable.BitmapDrawable

// Draws the dot where a walk ends (walkroute/): a dark circle with a white ring in it, as on the website.
// Returned as an image so the map can pin it on the place.
object DestinationPin {
    fun make(resources: Resources): BitmapDrawable {
        val d = resources.displayMetrics.density
        val size = (22 * d).toInt()
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val ink = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFF101A33.toInt() } // HomewardColors.Text
        c.drawCircle(size / 2f, size / 2f, size / 2f, ink)
        c.drawCircle(size / 2f, size / 2f, size / 2f - 4 * d, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFFFFFFF.toInt() })
        c.drawCircle(size / 2f, size / 2f, size / 2f - 7.5f * d, ink)
        return BitmapDrawable(resources, bmp)
    }
}
