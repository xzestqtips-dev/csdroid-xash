plugins { id("com.android.library") }

android {
	namespace = "su.xash.cs16lib"
	compileSdk = 35
	ndkVersion = "29.0.14206865"
	defaultConfig {
		minSdk = 21
		ndk { abiFilters += listOf("armeabi-v7a", "arm64-v8a") }
		externalNativeBuild { cmake {
			arguments += listOf("-DANDROID_STL=c++_static", "-DCMAKE_SHARED_LINKER_FLAGS=-Wl,--gc-sections -Wl,--icf=safe -flto=thin")
			cFlags += listOf("-ffunction-sections", "-fdata-sections", "-flto=thin")
			cppFlags += listOf("-ffunction-sections", "-fdata-sections", "-flto=thin")
		} }
	}
	externalNativeBuild {
		cmake {
			version = "3.22.1"
			path = file("../../../cs16-client/CMakeLists.txt")
		}
	}
	compileOptions {
		sourceCompatibility = JavaVersion.VERSION_11
		targetCompatibility = JavaVersion.VERSION_11
	}
	packaging { jniLibs { useLegacyPackaging = true } }
}
