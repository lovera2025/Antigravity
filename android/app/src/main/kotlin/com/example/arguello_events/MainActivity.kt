package com.example.arguello_events

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import android.content.pm.PackageManager
import android.net.wifi.WifiManager
import android.os.Build
import android.os.PowerManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    /// La Tele 1 oye a la Tele 2 que la busca por el wifi (`RedDeLaTele`).
    private var multicast: WifiManager.MulticastLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // La pantalla de la tablet de la barra no se apaga mientras VENDER está
        // abierta (`PantallaDespierta`, en lib/features/barra/services/), ni la
        // tele mientras muestra el tótem.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "junior_eventos/pantalla")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "despierta" -> {
                        if (call.arguments == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        // La central de la barra en un celular Android (5-dic-2026):
        // `lib/features/barra/central/central_en_el_celular.dart` y `ServicioDeLaCentral.kt`.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "junior_eventos/central")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "prender" -> {
                        try {
                            val texto = call.arguments as? String
                            // Se prende igual; si falta el permiso de los avisos, se pide y,
                            // con la respuesta, se vuelve a prender para que el aviso se vea
                            // (5-dic-2026: en el emulador el aviso no aparecía).
                            prenderLaCentral(texto)
                            if (faltaElPermisoDeAvisos()) {
                                textoDeLaCentral = texto
                                requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), PEDIDO_DE_AVISOS)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("central", e.message, null)
                        }
                    }
                    "apagar" -> {
                        stopService(Intent(this, ServicioDeLaCentral::class.java))
                        result.success(null)
                    }
                    // Si Android deja la app sin ahorro de batería (así no la frena de noche).
                    "sinAhorroDeBateria" -> {
                        val energia = getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(energia.isIgnoringBatteryOptimizations(packageName))
                    }
                    // Le pide a Android sacarle el ahorro de batería (un cartel de Android).
                    "sacarAhorroDeBateria" -> {
                        try {
                            startActivity(
                                Intent(
                                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                    Uri.parse("package:$packageName")
                                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                            result.success(true)
                        } catch (e: Exception) {
                            startActivity(
                                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        // La tele es el tótem (24-nov-2026): `lib/features/tele/red_de_la_tele.dart`.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "junior_eventos/red")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "multicast" -> {
                        try {
                            ponerMulticast(call.arguments == true)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("multicast", e.message, null)
                        }
                    }
                    // La página del iPhone de la barra (5-dic-2026), para la central en
                    // un celular: como la de la puerta, desde `barra_pagina/` del APK.
                    "copiarPagina" -> {
                        val carpeta = call.argument<String>("carpeta")
                        val destino = call.argument<String>("destino")
                        if (carpeta == null || destino == null || carpeta !in setOf("puesto", "barra_pagina")) {
                            result.success(false)
                        } else {
                            Thread {
                                val ok = try {
                                    copiarPagina(carpeta, File(destino))
                                } catch (e: Exception) {
                                    false
                                }
                                runOnUiThread { result.success(ok) }
                            }.start()
                        }
                    }
                    "copiarPuesto" -> {
                        val destino = call.arguments as? String
                        if (destino == null) {
                            result.success(false)
                        } else {
                            // Fuera del hilo de la pantalla: son unos cuantos MB.
                            Thread {
                                val ok = try {
                                    copiarPuesto(File(destino))
                                } catch (e: Exception) {
                                    false
                                }
                                runOnUiThread { result.success(ok) }
                            }.start()
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        // La tele instala sola su versión nueva (30-nov-2026, `actualizar_la_tele.dart`): el
        // APK que bajó, al instalador de Android. Si Android todavía no deja instalar desde
        // Junior Eventos, abre ese ajuste y contesta "permiso".
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "junior_eventos/instalar")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "instalar" -> {
                        val ruta = call.argument<String>("ruta")
                        if (ruta == null) {
                            result.error("instalar", "Sin el archivo", null)
                        } else {
                            try {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                    !packageManager.canRequestPackageInstalls()
                                ) {
                                    startActivity(
                                        Intent(
                                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                            Uri.parse("package:$packageName")
                                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    )
                                    result.success("permiso")
                                } else {
                                    val uri = FileProvider.getUriForFile(
                                        this, "$packageName.instalar", File(ruta)
                                    )
                                    startActivity(
                                        Intent(Intent.ACTION_VIEW)
                                            .setDataAndType(uri, "application/vnd.android.package-archive")
                                            .addFlags(
                                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                                    Intent.FLAG_ACTIVITY_NEW_TASK
                                            )
                                    )
                                    result.success("instalador")
                                }
                            } catch (e: Exception) {
                                result.error("instalar", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        // Lo que se sabe del aparato, para "Cómo anda" de la app de prueba de la
        // tele (25-nov-2026, `lib/features/tele/aparato_de_la_tele.dart`).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "junior_eventos/aparato")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "datos" -> Thread {
                        val datos = HashMap<String, Any?>()
                        datos["bits"] = if (android.os.Process.is64Bit()) 64 else 32
                        datos["modelo"] = "${Build.MANUFACTURER} ${Build.MODEL}".trim()
                        datos["dibuja"] = conQueDibuja()
                        runOnUiThread { result.success(datos) }
                    }.start()
                    // Si el aparato es una tele (30-nov-2026, `PunteroDeLaTele`): una Google TV
                    // (leanback) o cualquier aparato sin pantalla táctil. En una tablet, no.
                    "esTele" -> result.success(
                        packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK) ||
                            !packageManager.hasSystemFeature(PackageManager.FEATURE_TOUCHSCREEN)
                    )
                    // Solo la app de prueba los trae (Gradle los copia con
                    // JUNIOR_APK_DE_PRUEBA=1): los salones de verdad, sin nombres.
                    "salonesDePrueba" -> Thread {
                        val texto = try {
                            assets.open("salones_prueba/salones.json").bufferedReader().use { it.readText() }
                        } catch (e: Exception) {
                            null
                        }
                        runOnUiThread { result.success(texto) }
                    }.start()
                    else -> result.notImplemented()
                }
            }
    }

    /// Con qué dibuja Flutter: lo dice el motor en el registro de la app al
    /// arrancar ("Using the Impeller rendering backend (Vulkan)").
    private fun conQueDibuja(): String? {
        return try {
            val proceso = Runtime.getRuntime().exec(arrayOf("logcat", "-d", "-v", "raw", "-t", "3000"))
            val linea = proceso.inputStream.bufferedReader().useLines { lineas ->
                lineas.lastOrNull { it.contains("rendering backend") }
            }
            proceso.destroy()
            when {
                linea == null -> null
                linea.contains("Vulkan", ignoreCase = true) -> "Vulkan"
                linea.contains("OpenGL", ignoreCase = true) -> "OpenGL"
                else -> linea.trim().take(40)
            }
        } catch (e: Exception) {
            null
        }
    }

    private fun ponerMulticast(prender: Boolean) {
        if (prender) {
            if (multicast?.isHeld == true) return
            val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            val bloqueo = wifi.createMulticastLock("junior_eventos_tele")
            bloqueo.setReferenceCounted(false)
            bloqueo.acquire()
            multicast = bloqueo
        } else {
            multicast?.let { if (it.isHeld) it.release() }
            multicast = null
        }
    }

    /// Copia la página del celular (los archivos `puesto/` del APK) a [destino], una vez
    /// por versión instalada: la marca es la fecha en que se instaló el APK.
    private fun copiarPuesto(destino: File): Boolean = copiarPagina("puesto", destino)

    /// Copia una página que viene en el APK ([carpeta]: `puesto` o `barra_pagina`) a
    /// [destino], una vez por versión instalada.
    private fun copiarPagina(carpeta: String, destino: File): Boolean {
        val instalada = packageManager.getPackageInfo(packageName, 0).lastUpdateTime.toString()
        val marca = File(destino, ".version")
        if (marca.exists() && marca.readText() == instalada && File(destino, "index.html").exists()) {
            return true
        }
        val archivos = assets.list(carpeta) ?: return false
        if (archivos.isEmpty()) return false
        if (destino.exists()) destino.deleteRecursively()
        copiarCarpeta(carpeta, destino)
        marca.writeText(instalada)
        return File(destino, "index.html").exists()
    }

    /// El texto del aviso de la central mientras se espera el permiso de los avisos.
    private var textoDeLaCentral: String? = null

    private fun prenderLaCentral(texto: String?) {
        val intento = Intent(this, ServicioDeLaCentral::class.java)
            .putExtra(ServicioDeLaCentral.EXTRA_TEXTO, texto)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intento)
        } else {
            startService(intento)
        }
    }

    /// El aviso fijo de la central necesita el permiso de avisos desde Android 13. Si lo
    /// niegan, la central anda igual (el aviso no se ve).
    private fun faltaElPermisoDeAvisos(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PEDIDO_DE_AVISOS) return
        // Con el permiso, el servicio vuelve a publicar su aviso. Sin él, sigue igual.
        if (!faltaElPermisoDeAvisos()) {
            try {
                prenderLaCentral(textoDeLaCentral)
            } catch (e: Exception) {
                // La central sigue andando: solo no se ve el aviso.
            }
        }
        textoDeLaCentral = null
    }

    companion object {
        const val PEDIDO_DE_AVISOS = 8797
    }

    private fun copiarCarpeta(desde: String, hacia: File) {
        val hijos = assets.list(desde) ?: return
        if (hijos.isEmpty()) {
            // Un archivo (assets.list de un archivo devuelve vacío).
            hacia.parentFile?.mkdirs()
            assets.open(desde).use { entrada ->
                hacia.outputStream().use { salida -> entrada.copyTo(salida) }
            }
            return
        }
        hacia.mkdirs()
        for (hijo in hijos) {
            copiarCarpeta("$desde/$hijo", File(hacia, hijo))
        }
    }

    override fun onDestroy() {
        multicast?.let { if (it.isHeld) it.release() }
        multicast = null
        // La central de la barra corre en la app: si la app se cierra de verdad, el aviso
        // "Central de la barra prendida" se va con ella (6-dic-2026, la revisión de la
        // 6.9.14). Con la pantalla apagada la app no se cierra: esto no la apaga.
        if (isFinishing) stopService(Intent(this, ServicioDeLaCentral::class.java))
        super.onDestroy()
    }
}
