// One sample sheet row of a format that cannot be read in place (SpikeGLX, Open Ephys, NWB): the row's stream, sliced
// to its interval, written once as a compressed Zarr (kept with the results, in raw/) that the following steps read in
// place like an AIND stream
process EPHYS_CONVERT {
    tag "${meta.id}"
    label 'process_medium'
    // written once where it is kept, so every step and every published analyzer refer to its final location; the
    // folder is named after the row and its interval, and a re-run finds it there and skips the conversion
    storeDir { "${workflow.outputDir}/raw/${meta.id}_${start ?: 0}s-${end != null ? end + 's' : 'end'}" }

    input:
    tuple val(meta), val(format), path(input_data), val(stream), val(start), val(end)   // input_data: staged once

    output:
    tuple val(meta), path('ap/*.zarr', type: 'dir', arity: '1'), path('lfp/*.zarr', type: 'dir', arity: '0..*'), emit: zarr

    script:
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running convert_to_zarr.py..."
    convert_to_zarr.py \\
        --id '${meta.id}' \\
        --format '${format}' \\
        --input '${input_data}' \\
        --stream '${stream}' \\
        --start '${start}' \\
        --end '${end}' \\
        --n-jobs ${task.cpus}

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir -p ap/${meta.id}.zarr lfp/${meta.id}.zarr
    """
}
