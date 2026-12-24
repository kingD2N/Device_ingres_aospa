/*
 * SPDX-FileCopyrightText: 2026 kingD2N
 * SPDX-License-Identifier: Apache-2.0
 */

import android.content.om.IOverlayManager;
import android.content.om.OverlayIdentifier;
import android.content.om.OverlayManagerTransaction;
import android.os.ServiceManager;

/**
 * Melepas overlay buatan (fabricated) dari daftar OverlayManager, yang tidak bisa dilakukan
 * "cmd overlay". Dijalankan root lewat app_process oleh monetbersih.sh; argumen = "pemilik:nama".
 * dex-nya ditempel sebagai base64 di skrip itu.
 */
public final class LepasOverlay {
    public static void main(String[] args) {
        IOverlayManager om = IOverlayManager.Stub.asInterface(ServiceManager.getService("overlay"));
        for (String s : args) {
            int c = s.indexOf(':');
            if (c <= 0) continue;
            try {
                OverlayIdentifier id = new OverlayIdentifier(s.substring(0, c), s.substring(c + 1));
                om.commit(new OverlayManagerTransaction.Builder().unregisterFabricatedOverlay(id).build());
                System.out.println("dilepas: " + s);
            } catch (Throwable t) {
                System.out.println("gagal  : " + s + " (" + t + ")");
            }
        }
    }
}
