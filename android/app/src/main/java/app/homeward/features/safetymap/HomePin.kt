package app.homeward.features.safetymap

import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.drawable.BitmapDrawable

// Draws the small pin for the place she is staying (stay/): a flat blue circle with a white edge and a white
// house in it. Returned as an image so the map can pin it on the address.
object HomePin {
    fun make(resources: Resources): BitmapDrawable {
        val d = resources.displayMetrics.density
        val size = (30 * d).toInt()
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val white = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFFFFFFF.toInt() }
        c.drawCircle(size / 2f, size / 2f, size / 2f, white)
        c.drawCircle(size / 2f, size / 2f, size / 2f - 2 * d, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFF2F6BFF.toInt() }) // HomewardColors.Primary
        // The house: a roof and a body, on a 30-unit grid.
        val house = Path().apply {
            moveTo(15 * d, 7.5f * d); lineTo(23 * d, 14.5f * d); lineTo(20.5f * d, 14.5f * d); lineTo(20.5f * d, 21.5f * d)
            lineTo(9.5f * d, 21.5f * d); lineTo(9.5f * d, 14.5f * d); lineTo(7 * d, 14.5f * d); close()
        }
        c.drawPath(house, white)
        return BitmapDrawable(resources, bmp)
    }
}
