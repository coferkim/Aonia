#pragma once

#include <windows.h>
#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <memory>

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
VerifyWebViewChannel(HWND parent_window, flutter::BinaryMessenger* messenger);
