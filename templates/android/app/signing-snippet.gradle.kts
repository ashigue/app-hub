// À intégrer dans android/app/build.gradle.kts (projets Flutter récents, Kotlin DSL).
// Si votre fichier est android/app/build.gradle (Groovy), voir la doc Flutter :
// https://docs.flutter.dev/deployment/android#configure-signing-in-gradle
// Le hub crée android/key.properties sur le runner ; en local, créez-le vous-même (et ne le committez pas).

import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    // ... votre config existante ...

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            // remplace signingConfigs.getByName("debug")
            signingConfig = signingConfigs.getByName("release")
        }
    }
}
