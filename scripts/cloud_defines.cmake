set(cloud_env "${CMAKE_CURRENT_LIST_DIR}/../.env")
set(cloud_script "${CMAKE_CURRENT_LIST_DIR}/cloud_defines.dart")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${cloud_env}" "${cloud_script}")
if(EXISTS "${cloud_env}")
  set(existing_defines "")
  foreach(entry IN LISTS FLUTTER_TOOL_ENVIRONMENT)
    if(entry MATCHES "^DART_DEFINES=(.*)$")
      set(existing_defines "${CMAKE_MATCH_1}")
    endif()
  endforeach()
  execute_process(
    COMMAND "${FLUTTER_ROOT}/bin/cache/dart-sdk/bin/dart${CMAKE_EXECUTABLE_SUFFIX}"
            "${cloud_script}" "${existing_defines}"
    OUTPUT_VARIABLE cloud_defines OUTPUT_STRIP_TRAILING_WHITESPACE
    RESULT_VARIABLE cloud_status
  )
  if(NOT cloud_status EQUAL 0)
    message(FATAL_ERROR "Cannot load Aurora cloud configuration from .env")
  endif()
  if(cloud_defines)
    list(FILTER FLUTTER_TOOL_ENVIRONMENT EXCLUDE REGEX "^DART_DEFINES=")
    if(existing_defines)
      string(APPEND existing_defines ",")
    endif()
    list(APPEND FLUTTER_TOOL_ENVIRONMENT "DART_DEFINES=${existing_defines}${cloud_defines}")
  endif()
endif()
