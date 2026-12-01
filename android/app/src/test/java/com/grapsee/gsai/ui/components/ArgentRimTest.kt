package com.grapsee.gsai.ui.components

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ArgentRimTest {
    @Test fun inlineLabelsKeepGlassWithoutCastingSmallCardShadows() {
        val label = GsGlassRole.InlineLabel
        assertTrue(label.elevation == GsGlassRole.Sunken.elevation)
        assertTrue(label.fillAlpha > 0f && label.fillAlpha < 1f)
        assertTrue(label.veilingAlpha > 0f)
        assertTrue(label.rimStrength > GsGlassRole.Sunken.rimStrength)
    }

    @Test fun compactRimHasStrongerReflectionWithoutChangingPanelProfile() {
        for (dark in listOf(false, true)) {
            val compact = argentRimProfile(dark, compact = true)
            val regular = argentRimProfile(dark, compact = false)
            assertTrue(compact.light > regular.light)
            assertTrue(compact.maxAlpha > regular.maxAlpha)
            assertTrue(compact.minAlpha < compact.maxAlpha)
            assertTrue(compact.maxAlpha <= 1f)
        }
    }

    @Test fun staticRimTexturesReuseAspectAcrossDensities() {
        assertTrue(argentTextureAspectKey(44f, 44f) == argentTextureAspectKey(132f, 132f))
        assertTrue(argentTextureAspectKey(132f, 66f) == argentTextureAspectKey(88f, 44f))
        assertTrue(argentTextureAspectKey(44f, 44f) != argentTextureAspectKey(88f, 44f))
        assertTrue(argentTextureAspectKey(300f, 100f) == argentTextureAspectKey(500f, 100f))
    }

    @Test fun compactGlassKeepsDepthWithoutPanelSizedShadows() {
        val compact = GsGlassRole.CompactControl
        assertTrue(compact.elevation < GsGlassRole.Elevated.elevation)
        assertTrue(compact.elevation < GsGlassRole.FloatingControl.elevation)
        assertTrue(compact.fillAlpha > GsGlassRole.FloatingControl.fillAlpha)
        assertTrue(compact.rimStrength >= GsGlassRole.Elevated.rimStrength)
    }

    @Test fun onlyComponentSizedSurfacesReceiveTheRim() {
        assertTrue(argentComponentSize(40f,40f))
        assertTrue(argentComponentSize(360f,96f))
        assertFalse(argentComponentSize(360f,780f))
        assertFalse(argentComponentSize(780f,360f))
        assertFalse(argentComponentSize(5f,5f))
        assertTrue(argentComponentSize(248f, 540f, overlay = true))
        assertTrue(argentComponentSize(360f, 780f, overlay = true))
        assertTrue(argentComponentSize(780f, 360f, overlay = true))
        assertTrue(argentComponentSize(360f, 1200f, overlay = true))
        assertTrue(argentComponentSize(1366f, 1024f, overlay = true))
        assertFalse(argentComponentSize(1366f, 1024f))
        assertFalse(argentComponentSize(2049f, 500f, overlay = true))
        assertFalse(argentComponentSize(Float.NaN, 40f, overlay = true))
    }

    @Test fun directionalRimHasMutedFixedCornerHighlights() {
        val dark = floatArrayOf(.07f,.38f)
        val topLeft = ArgentRimSample.alpha(0.0,0.0,dark)
        val topRight = ArgentRimSample.alpha(1.0,0.0,dark)
        val bottomRight = ArgentRimSample.alpha(1.0,1.0,dark)
        assertTrue(topLeft > topRight + 50)
        assertTrue(topLeft == bottomRight)
        assertTrue(topLeft <= 97)
    }

    @Test fun upstreamFieldHasSpatialReflectionBandsAndTimeEvolution() {
        val light = floatArrayOf(248/255f,250/255f,252/255f)
        val dark = floatArrayOf(35/255f,38/255f,43/255f)
        fun sample(t: Double) = (0..120 step 4).map {
            ArgentRimSample.color(it.toDouble(),0.5,120.0,48.0,t,light,dark,.015)
                .joinToString(",")
        }
        val initial = sample(3.4)
        assertTrue(initial.toSet().size > 8)
        assertTrue(initial != sample(4.4))
    }
}
