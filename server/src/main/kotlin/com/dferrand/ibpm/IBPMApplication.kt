package com.dferrand.ibpm

import org.springframework.boot.autoconfigure.SpringBootApplication
import org.springframework.boot.runApplication

@SpringBootApplication
class IBPMApplication

fun main(args: Array<String>) {
    val app = org.springframework.boot.SpringApplication(IBPMApplication::class.java)
    if (System.getProperty("os.name").equals("OS/400", ignoreCase = true)) {
        app.setAdditionalProfiles("ibmi")
    }
    app.run(*args)
}
