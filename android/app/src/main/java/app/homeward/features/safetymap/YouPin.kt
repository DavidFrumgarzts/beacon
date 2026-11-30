package app.homeward.features.safetymap

import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.drawable.BitmapDrawable

// Draws "you" on the street map, the same as on the website and the iPhone: a green circle with a white edge and a
// white arrow, pointing up. SafetyMapView turns it the way she faces.
// Returned as an image so the map can pin it on her position.
object YouPin {
    fun make(resources: Resources): BitmapDrawable {
        val d = resources.displayMetrics.density
        val size = (34 * d).toInt()
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.drawCircle(size / 2f, size / 2f, size / 2f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFFFFFFF.toInt() })
        c.drawCircle(size / 2f, size / 2f, size / 2f - 2 * d, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFF22A06B.toInt() }) // HomewardColors.Green
        // The website's arrow on its 34-unit grid: tip at the top, a notch at the back.
        val arrow = Path().apply { moveTo(17 * d, 8.5f * d); lineTo(24 * d, 25 * d); lineTo(17 * d, 21 * d); lineTo(10 * d, 25 * d); close() }
        c.drawPath(arrow, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0xFFFFFFFF.toInt(); style = Paint.Style.STROKE; strokeWidth = 2.4f * d; strokeJoin = Paint.Join.ROUND
        })
        return BitmapDrawable(resources, bmp)
    }
}
