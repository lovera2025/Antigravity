package com.example.arguello_events

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/// **La central de la barra en un celular Android** (5-dic-2026): mientras está prendida,
/// Android no la duerme. Un servicio en primer plano con su aviso fijo ("Central de la
/// barra prendida") y los bloqueos de CPU, wifi y multicast. La central de verdad corre en
/// la app (Dart); esto solo evita que Android la congele con la pantalla apagada.
///
/// Lo prende y lo apaga `lib/features/barra/central/central_en_el_celular.dart` por el
/// canal `junior_eventos/central` (`MainActivity.kt`).
class ServicioDeLaCentral : Service() {
    private var cpu: PowerManager.WakeLock? = null
    private var wifi: WifiManager.WifiLock? = null
    private var multicast: WifiManager.MulticastLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Sin el pedido de la app (Android lo levantó solo) no hay central que cuidar: no se
        // muestra un aviso que diga que está prendida.
        if (intent == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        val texto = intent.getStringExtra(EXTRA_TEXTO) ?: "Las tablets de la barra están conectadas a este celular."
        val aviso = armarAviso(texto)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(ID_DEL_AVISO, aviso, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } else {
            startForeground(ID_DEL_AVISO, aviso)
        }
        tomarLosBloqueos()
        // La central de verdad corre en la app (Dart): si Android mata el proceso, levantar
        // solo el servicio dejaría el aviso prendido sin central (6-dic-2026, la revisión de
        // la 6.9.14). La central vuelve cuando se abre la app.
        return START_NOT_STICKY
    }

    /// Sacaron la app de las recientes: la central se fue con ella, y el aviso también.
    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        soltarLosBloqueos()
        super.onDestroy()
    }

    private fun armarAviso(texto: String): Notification {
        val avisos = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            avisos.createNotificationChannel(
                NotificationChannel(CANAL, "Central de la barra", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Avisa que este celular es la central de la barra"
                    setShowBadge(false)
                }
            )
        }
        // Tocar el aviso vuelve a la app.
        val abrir = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val armador = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CANAL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return armador
            .setContentTitle("Central de la barra prendida")
            .setContentText(texto)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setOngoing(true)
            .setContentIntent(abrir)
            .build()
    }

    private fun tomarLosBloqueos() {
        if (cpu?.isHeld != true) {
            val energia = getSystemService(Context.POWER_SERVICE) as PowerManager
            cpu = energia.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "junior_eventos:central").apply {
                setReferenceCounted(false)
                acquire()
            }
        }
        val red = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        if (wifi?.isHeld != true) {
            @Suppress("DEPRECATION")
            val modo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                WifiManager.WIFI_MODE_FULL_LOW_LATENCY
            } else {
                WifiManager.WIFI_MODE_FULL_HIGH_PERF
            }
            wifi = red.createWifiLock(modo, "junior_eventos:central").apply {
                setReferenceCounted(false)
                acquire()
            }
        }
        // Las tablets preguntan "¿dónde está la central?" a toda la red: sin esto, Android
        // tira la pregunta con la pantalla apagada.
        if (multicast?.isHeld != true) {
            multicast = red.createMulticastLock("junior_eventos:central").apply {
                setReferenceCounted(false)
                acquire()
            }
        }
    }

    private fun soltarLosBloqueos() {
        cpu?.let { if (it.isHeld) it.release() }
        cpu = null
        wifi?.let { if (it.isHeld) it.release() }
        wifi = null
        multicast?.let { if (it.isHeld) it.release() }
        multicast = null
    }

    companion object {
        const val CANAL = "central_de_la_barra"
        const val ID_DEL_AVISO = 8797
        const val EXTRA_TEXTO = "texto"
    }
}
