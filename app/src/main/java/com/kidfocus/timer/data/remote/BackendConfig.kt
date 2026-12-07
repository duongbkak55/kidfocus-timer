package com.kidfocus.timer.data.remote

import android.content.Context
import com.kidfocus.timer.BuildConfig
import dagger.hilt.android.qualifiers.ApplicationContext
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Chọn backend cho các AI/account call: Firebase callable (mặc định, production)
 * hoặc OCI REST (migration M3). Cờ runtime trong SharedPreferences cho phép rollback
 * tức thì; giá trị mặc định lấy từ BuildConfig.OCI_BACKEND_DEFAULT (false ở production,
 * true ở APK test của M3).
 */
@Singleton
class BackendConfig @Inject constructor(@ApplicationContext context: Context) {
    private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    val ociBaseUrl: String
        get() = BuildConfig.OCI_API_BASE_URL.trim().trimEnd('/')

    fun useOciRest(): Boolean =
        ociBaseUrl.isNotBlank() && prefs.getBoolean(KEY_USE_OCI, BuildConfig.OCI_BACKEND_DEFAULT)

    fun setUseOciRest(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_USE_OCI, enabled).apply()
    }

    private companion object {
        const val PREFS_NAME = "backend"
        const val KEY_USE_OCI = "use_oci_rest"
    }
}
