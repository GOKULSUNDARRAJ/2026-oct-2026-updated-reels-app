package com.zecast.dealdio.utils

import okhttp3.ResponseBody

interface ResponseListener {
    fun onSuccess(response: ResponseBody?)
    fun onFailure(text: String?)
}