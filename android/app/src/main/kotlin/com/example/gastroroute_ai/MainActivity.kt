package com.example.gastroroute_ai

import android.content.Context
import com.baseflow.geolocator.GeolocatorPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache

/**
 * Mientras se graba una ruta, el motor de Flutter sobrevive al cierre de la app.
 *
 * El GPS lo recoge código Dart: si el motor se destruye con la pantalla (cerrar desde recientes), el
 * servicio en primer plano sigue ahí con su aviso fijo pero ya no graba nadie. Con el motor guardado, el
 * servicio mantiene vivo el proceso y la grabación continúa; al volver a abrir se engancha al mismo.
 */
class MainActivity : FlutterActivity() {

    override fun provideFlutterEngine(context: Context): FlutterEngine? =
        FlutterEngineCache.getInstance().get(MOTOR)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        FlutterEngineCache.getInstance().put(MOTOR, flutterEngine)
    }

    override fun shouldDestroyEngineWithHost(): Boolean {
        if (grabando()) return false
        FlutterEngineCache.getInstance().remove(MOTOR)
        return true
    }

    /**
     * El plugin del GPS se desconecta para siempre al quedarse sin pantalla: se registra de nuevo, ya sin
     * ella, y Dart vuelve a pedir las posiciones (RouteTrackingManager).
     */
    override fun onDestroy() {
        val motor = if (grabando()) flutterEngine else null
        super.onDestroy()
        motor?.plugins?.let {
            it.remove(GeolocatorPlugin::class.java)
            it.add(GeolocatorPlugin())
        }
    }

    /** La clave la escribe RouteTrackingManager al grabar y la borra al terminar o descartar. */
    private fun grabando() =
        getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .contains("flutter.tracking_id")

    private companion object {
        const val MOTOR = "gastroroute"
    }
}
