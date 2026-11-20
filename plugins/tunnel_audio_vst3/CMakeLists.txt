cmake_minimum_required(VERSION 3.25)
project(TunnelAudioPlugin VERSION 0.4.1 LANGUAGES CXX)

if(NOT WIN32 OR NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
  message(FATAL_ERROR "This prototype targets Windows x64.")
endif()
if(NOT EXISTS "${VST3_SDK_ROOT}/CMakeLists.txt")
  message(FATAL_ERROR "Set VST3_SDK_ROOT to the official VST3 SDK 3.8.0 checkout. No automatic download.")
endif()
file(TO_CMAKE_PATH "${VST3_SDK_ROOT}" VST3_SDK_ROOT)
# Never install/symlink into the user's REAPER/VST folders while building tests.
set(SMTG_CREATE_PLUGIN_LINK OFF CACHE BOOL "" FORCE)
set(SMTG_ENABLE_VSTGUI_SUPPORT OFF CACHE BOOL "" FORCE)
set(SMTG_ENABLE_VST3_PLUGIN_EXAMPLES OFF CACHE BOOL "" FORCE)
set(SMTG_ENABLE_VST3_HOSTING_EXAMPLES ON CACHE BOOL "" FORCE)
set(SMTG_RUN_VST_VALIDATOR ON CACHE BOOL "" FORCE)
add_subdirectory("${VST3_SDK_ROOT}" "${CMAKE_BINARY_DIR}/sdk")
add_subdirectory("../../packages/tunnel_audio" "${CMAKE_BINARY_DIR}/audio-core")

smtg_add_vst3plugin(TunnelAudio source/plugin.cpp)
target_compile_features(TunnelAudio PRIVATE cxx_std_17)
target_compile_definitions(TunnelAudio PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
target_link_libraries(TunnelAudio PRIVATE sdk tunnel_audio_core user32 gdi32)

if(BUILD_TESTING)
  include(CTest)
  add_executable(tunnel_vst_bridge_test
    tests/bridge_test.cpp
    "${VST3_SDK_ROOT}/public.sdk/source/vst/hosting/module_win32.cpp")
  target_compile_features(tunnel_vst_bridge_test PRIVATE cxx_std_17)
  target_compile_definitions(tunnel_vst_bridge_test PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(tunnel_vst_bridge_test PRIVATE sdk_hosting tunnel_audio_sender user32)
  add_dependencies(tunnel_vst_bridge_test TunnelAudio)
  add_test(NAME tunnel_vst_bridge COMMAND tunnel_vst_bridge_test
    "${CMAKE_BINARY_DIR}/VST3/$<CONFIG>/TunnelAudio.vst3")
endif()
