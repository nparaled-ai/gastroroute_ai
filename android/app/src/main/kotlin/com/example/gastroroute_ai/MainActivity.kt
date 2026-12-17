package com.example.gastroroute_ai

import android.content.Context
import android.os.Bundle
import com.baseflow.geolocator.GeolocatorPlugin
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugins.GeneratedPluginRegistrant

/**
 * Mientras se graba una ruta, el motor de Flutter sobrevive al cierre de la app.
 *
 * El GPS lo recoge código Dart: si el motor se destruye con la pantalla (cerrar desde recientes), el
 * servicio en primer plano sigue ahí con su aviso fijo pero ya no graba nadie. Con el motor guardado, el
 * servicio mantiene vivo el proceso y la grabación continúa; al volver a abrir se engancha al mismo.
 *
 * Es FlutterFragmentActivity (y no FlutterActivity) porque la huella (local_auth) necesita un FragmentActivity.
 * Ahí el fragmento decide al CREARSE si destruye el motor, antes de saber si se va a grabar; por eso el motor
 * es siempre de la caché, el fragmento nunca lo destruye y esta clase lo destruye al cerrarse si no se graba.
 */
class MainActivity : FlutterFragmentActivity() {

    override fun getCachedEngineId(): String = MOTOR

    /** El motor es nuestro: lo cerramos en [onDestroy], no el fragmento. */
    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        val cache = FlutterEngineCache.getInstance()
        if (!cache.contains(MOTOR)) {
            val motor = FlutterEngine(this)
            motor.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
            // Los plugins se registran una sola vez, al crear el motor.
            GeneratedPluginRegistrant.registerWith(motor)
            cache.put(MOTOR, motor)
        }
        super.onCreate(savedInstanceState)
    }

    /** Ya están registrados en [onCreate]: volver a hacerlo en cada pantalla los duplicaría. */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {}

    /**
     * Sin grabación, al cerrar la pantalla el motor se destruye y se saca de la caché (si solo se recrea por un
     * cambio de configuración, se deja para la pantalla nueva). Grabando, el motor sigue vivo y el plugin del GPS,
     * que se desconecta para siempre al quedarse sin pantalla, se registra de nuevo y Dart vuelve a pedir las
     * posiciones (RouteTrackingManager).
     */
    override fun onDestroy() {
        val motor = FlutterEngineCache.getInstance().get(MOTOR)
        val cerrar = isFinishing && !grabando()
        super.onDestroy()
        if (cerrar) {
            FlutterEngineCache.getInstance().remove(MOTOR)
            motor?.destroy()
        } else if (motor != null && grabando()) {
            motor.plugins.let {
                it.remove(GeolocatorPlugin::class.java)
                it.add(GeolocatorPlugin())
            }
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
