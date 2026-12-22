// Merge the QC results (aind-ephys-qc-collector)
process EPHYS_QCCOLLECTOR {
    tag "${meta.id}"
    label 'process_single'

    input:
    tuple val(meta), path(qc_json), path(qc_figures)   // the row's quality_control_<recording>.json files and folders
    val(step_params)    // the step's parameters: the JSON text of its params.json (stepParams; only logging is read)

    output:
    tuple val(meta), path('quality_control.json'), emit: json
    tuple val(meta), path('quality_control', type: 'dir'), emit: figures

    script:
    """
    #!/usr/bin/env bash
    set -e
    export OMP_NUM_THREADS=${task.cpus} MKL_NUM_THREADS=${task.cpus} OPENBLAS_NUM_THREADS=${task.cpus} NUMBA_NUM_THREADS=${task.cpus}

    cat > params.json <<'PARAMS_EOF'
${step_params}
PARAMS_EOF

    echo "[${task.tag}] running quality_control_collector.py..."
    quality_control_collector.py \\
        --params params.json \\
        --acquisition-name '${meta.acquisition ?: meta.id}' \\
        --qc-json ${qc_json} \\
        --qc-figures ${qc_figures}

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir quality_control
    touch quality_control.json
    """
}
