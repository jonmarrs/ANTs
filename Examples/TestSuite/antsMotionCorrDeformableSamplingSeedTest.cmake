# antsMotionCorr GDF and SyN stages must honor metric sampling and --random-seed.
# Before the fix, GDF ignored MetricSamplingReinitializeSeed, and SyN ignored
# sampling strategy, percentage, and the seed. Images are written here, so the
# test needs no ExternalData fixtures.
file(MAKE_DIRECTORY "${TEST_OUTPUT_DIR}")

# Write a MetaImage of a Gaussian-like blob, one frame per center in ARGN.
function(write_blob_image file width)
  set(values "")
  foreach(center IN LISTS ARGN)
    string(REPLACE ":" ";" center "${center}")
    list(GET center 0 cx)
    list(GET center 1 cy)
    math(EXPR last "${width} - 1")
    foreach(y RANGE 0 ${last})
      foreach(x RANGE 0 ${last})
        math(EXPR value "400 - ((${x} - ${cx}) * (${x} - ${cx}) + (${y} - ${cy}) * (${y} - ${cy})) * 8")
        if(value LESS 0)
          set(value 0)
        endif()
        string(APPEND values "${value} ")
      endforeach()
    endforeach()
  endforeach()
  list(LENGTH ARGN frames)
  if(frames EQUAL 1)
    set(header "NDims = 2\nElementSpacing = 1 1\nDimSize = ${width} ${width}")
  else()
    set(header "NDims = 3\nElementSpacing = 1 1 1\nDimSize = ${width} ${width} ${frames}")
  endif()
  file(WRITE "${file}"
    "ObjectType = Image\n${header}\nBinaryData = False\nElementType = MET_FLOAT\nElementDataFile = LOCAL\n${values}\n")
endfunction()

function(run_moco name transform metric)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E env --unset=ANTS_RANDOM_SEED ITK_GLOBAL_DEFAULT_NUMBER_OF_THREADS=1
      "${ANTS_MOTION_CORR}" -d 2 -u 1 -e 1 -w 1 --random-seed 7
      -m "${metric}"
      -t "${transform}" -i 5x2 -s 1x0 -f 2x1
      -o "[${TEST_OUTPUT_DIR}/${name}_,${TEST_OUTPUT_DIR}/${name}_out.mha]"
    RESULT_VARIABLE result OUTPUT_VARIABLE stdout ERROR_VARIABLE stderr)
  if(NOT "${result}" STREQUAL "0")
    message(FATAL_ERROR "antsMotionCorr ${name} failed (${result}):\n${stdout}\n${stderr}")
  endif()
endfunction()

write_blob_image("${TEST_OUTPUT_DIR}/fixed.mha" 24 "12:12")
write_blob_image("${TEST_OUTPUT_DIR}/series.mha" 24 "12:12" "14:12")

set(fixed "${TEST_OUTPUT_DIR}/fixed.mha")
set(series "${TEST_OUTPUT_DIR}/series.mha")

# GDF with Regular/Random sampling and a fixed seed must be repeatable.
foreach(strategy Regular Random)
  string(TOLOWER "${strategy}" strategy_lower)
  set(metric "MI[${fixed},${series},1,32,${strategy},0.25]")
  run_moco("gdf_${strategy_lower}_1" "GaussianDisplacementField[0.15,3,0.5]" "${metric}")
  run_moco("gdf_${strategy_lower}_2" "GaussianDisplacementField[0.15,3,0.5]" "${metric}")
  foreach(output _Warp.nii.gz _out.mha)
    file(SHA256 "${TEST_OUTPUT_DIR}/gdf_${strategy_lower}_1${output}" hash1)
    file(SHA256 "${TEST_OUTPUT_DIR}/gdf_${strategy_lower}_2${output}" hash2)
    if(NOT hash1 STREQUAL hash2)
      message(FATAL_ERROR
        "GDF with ${strategy} sampling and --random-seed 7 is not repeatable for ${output}")
    endif()
  endforeach()
endforeach()

# SyN with Regular sampling and a fixed seed must be repeatable.
set(syn_regular_metric "MI[${fixed},${series},1,32,Regular,0.25]")
run_moco(syn_regular_1 "SyN[0.1,3,0]" "${syn_regular_metric}")
run_moco(syn_regular_2 "SyN[0.1,3,0]" "${syn_regular_metric}")
foreach(output _Warp.nii.gz _out.mha)
  file(SHA256 "${TEST_OUTPUT_DIR}/syn_regular_1${output}" hash1)
  file(SHA256 "${TEST_OUTPUT_DIR}/syn_regular_2${output}" hash2)
  if(NOT hash1 STREQUAL hash2)
    message(FATAL_ERROR
      "SyN with Regular sampling and --random-seed 7 is not repeatable for ${output}")
  endif()
endforeach()

# SyN with Random sampling and a fixed seed must be repeatable.
set(syn_random_metric "MI[${fixed},${series},1,32,Random,0.25]")
run_moco(syn_random_1 "SyN[0.1,3,0]" "${syn_random_metric}")
run_moco(syn_random_2 "SyN[0.1,3,0]" "${syn_random_metric}")
foreach(output _Warp.nii.gz _out.mha)
  file(SHA256 "${TEST_OUTPUT_DIR}/syn_random_1${output}" hash1)
  file(SHA256 "${TEST_OUTPUT_DIR}/syn_random_2${output}" hash2)
  if(NOT hash1 STREQUAL hash2)
    message(FATAL_ERROR
      "SyN with Random sampling and --random-seed 7 is not repeatable for ${output}")
  endif()
endforeach()

# SyN with no sampling strategy keeps dense sampling (NONE). Two seeded runs
# must still match, and the dense result must differ from Regular sampling.
set(syn_none_metric "MI[${fixed},${series},1,32]")
run_moco(syn_none_1 "SyN[0.1,3,0]" "${syn_none_metric}")
run_moco(syn_none_2 "SyN[0.1,3,0]" "${syn_none_metric}")
file(SHA256 "${TEST_OUTPUT_DIR}/syn_none_1_Warp.nii.gz" none1)
file(SHA256 "${TEST_OUTPUT_DIR}/syn_none_2_Warp.nii.gz" none2)
if(NOT none1 STREQUAL none2)
  message(FATAL_ERROR "SyN with default (NONE) sampling is not repeatable with --random-seed 7")
endif()
file(SHA256 "${TEST_OUTPUT_DIR}/syn_regular_1_Warp.nii.gz" regular)
if(none1 STREQUAL regular)
  message(FATAL_ERROR
    "SyN Regular,0.25 sampling gave the same Warp as dense (NONE) sampling; sampling was ignored")
endif()
file(SHA256 "${TEST_OUTPUT_DIR}/syn_random_1_Warp.nii.gz" random)
if(none1 STREQUAL random)
  message(FATAL_ERROR
    "SyN Random,0.25 sampling gave the same Warp as dense (NONE) sampling; sampling was ignored")
endif()
