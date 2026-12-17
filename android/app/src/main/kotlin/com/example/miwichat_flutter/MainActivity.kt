package com.example.miwichat_flutter

import android.media.AudioManager
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onResume() {
        super.onResume()
        // El micro de las notas de voz deja el teléfono en el volumen de
        // llamada. Las teclas deben mover el volumen de la música del juego.
        volumeControlStream = AudioManager.STREAM_MUSIC
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        // El lienzo de la partida marca cualquier tecla como consumida. Si
        // Android no recibe las de volumen, no se puede cambiar con el
        // teléfono mientras el juego está abierto.
        val volumen = event.keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
            event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN ||
            event.keyCode == KeyEvent.KEYCODE_VOLUME_MUTE
        if (volumen) {
            onUserInteraction()
            return false
        }
        return super.dispatchKeyEvent(event)
    }
}
