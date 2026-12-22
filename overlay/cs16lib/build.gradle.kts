plugins { id("com.android.library") }

android {
	namespace = "su.xash.cs16lib"
	compileSdk = 35
	ndkVersion = "29.0.14206865"
	defaultConfig {
		minSdk = 21
		ndk { abiFilters += listOf("armeabi-v7a", "arm64-v8a") }
		externalNativeBuild { cmake {
			// -O3 stated outright for Release: the engine libs are -O3, and this way the client libs
			// do not depend on whatever the NDK toolchain file picks (it can favour size on some ABIs)
			arguments += listOf("-DANDROID_STL=c++_static", "-DCMAKE_SHARED_LINKER_FLAGS=-Wl,--gc-sections -Wl,--icf=safe -flto=thin",
				"-DCMAKE_C_FLAGS_RELEASE=-O3 -DNDEBUG", "-DCMAKE_CXX_FLAGS_RELEASE=-O3 -DNDEBUG")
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
