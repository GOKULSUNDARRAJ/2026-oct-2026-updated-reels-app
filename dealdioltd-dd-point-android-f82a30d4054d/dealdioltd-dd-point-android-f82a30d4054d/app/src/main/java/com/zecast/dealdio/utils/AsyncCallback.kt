package com.zecast.dealdio.utils

interface AsyncCallback {
    fun setResponse(responseCode: Int?, responseStr: String?)
    fun setException(e: String?)
}