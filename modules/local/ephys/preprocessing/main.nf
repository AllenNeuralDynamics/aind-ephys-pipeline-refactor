// Phase shift, filtering, denoising, motion correction (aind-ephys-preprocessing)
process EPHYS_PREPROCESSING {
    tag 'preprocessing'
    label 'process_cpu'

    input:
    tuple val(meta), path(job)
    path session, stageAs: 'ecephys_session/*'   // the session's metadata files (data_description.json, ...)

    output:
    tuple val(meta), path('preprocessed_*', arity: '1..*'), emit: preprocessed
    tuple val(meta), path('binary_*', arity: '0..*'), emit: binary
    tuple val(meta), path('motion_*', arity: '0..*'), emit: motion
    tuple val(meta), path('motioncorrected_*', arity: '0..*'), emit: motioncorrected
    tuple val(meta), path('preprocessedviz_*', arity: '1'), emit: viz
    tuple val(meta), path('data_process_preprocessing_*.json', arity: '0..*'), emit: data_process
    tuple val(meta), path('preprocessing_*', arity: '0..*'), emit: metadata

    script:
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running preprocessing.py..."
    preprocessing.py \\
        --session ecephys_session \\
        --job ${job} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --job_kwargs.chunk_duration '${params.preprocessing.job_kwargs.chunk_duration}' \\
        --job_kwargs.progress_bar '${params.preprocessing.job_kwargs.progress_bar}' \\
        --job_kwargs.mp_context '${params.preprocessing.job_kwargs.mp_context}' \\
        --filter_type '${params.preprocessing.filter_type}' \\
        --remove_out_channels '${params.preprocessing.remove_out_channels}' \\
        --remove_bad_channels '${params.preprocessing.remove_bad_channels}' \\
        --min_preprocessing_duration '${params.preprocessing.min_preprocessing_duration}' \\
        --max_bad_channel_fraction '${params.preprocessing.max_bad_channel_fraction}' \\
        --denoising_strategy '${params.preprocessing.denoising_strategy}' \\
        --default_preprocessing_pipeline.phase_shift.margin_ms '${params.preprocessing.default_preprocessing_pipeline.phase_shift.margin_ms}' \\
        --default_preprocessing_pipeline.highpass_filter.freq_min '${params.preprocessing.default_preprocessing_pipeline.highpass_filter.freq_min}' \\
        --default_preprocessing_pipeline.bandpass_filter.freq_min '${params.preprocessing.default_preprocessing_pipeline.bandpass_filter.freq_min}' \\
        --default_preprocessing_pipeline.bandpass_filter.freq_max '${params.preprocessing.default_preprocessing_pipeline.bandpass_filter.freq_max}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.method '${params.preprocessing.default_preprocessing_pipeline.detect_and_remove_bad_channels.method}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.dead_channel_threshold '${params.preprocessing.default_preprocessing_pipeline.detect_and_remove_bad_channels.dead_channel_threshold}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.noisy_channel_threshold '${params.preprocessing.default_preprocessing_pipeline.detect_and_remove_bad_channels.noisy_channel_threshold}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.outside_channel_threshold '${params.preprocessing.default_preprocessing_pipeline.detect_and_remove_bad_channels.outside_channel_threshold}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.outside_channels_location '${params.preprocessing.default_preprocessing_pipeline.detect_and_remove_bad_channels.outside_channels_location}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.n_neighbors '${params.preprocessing.default_preprocessing_pipeline.detect_and_remove_bad_channels.n_neighbors}' \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.channel_filters ${params.preprocessing.default_preprocessing_pipeline.detect_and_remove_bad_channels.channel_filters?.join(' ') ?: 'null'} \\
        --default_preprocessing_pipeline.detect_and_remove_bad_channels.seed '${params.preprocessing.default_preprocessing_pipeline.detect_and_remove_bad_channels.seed}' \\
        --default_preprocessing_pipeline.common_reference.reference '${params.preprocessing.default_preprocessing_pipeline.common_reference.reference}' \\
        --default_preprocessing_pipeline.common_reference.operator '${params.preprocessing.default_preprocessing_pipeline.common_reference.operator}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.n_channel_pad '${params.preprocessing.default_preprocessing_pipeline.highpass_spatial_filter.n_channel_pad}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.n_channel_taper '${params.preprocessing.default_preprocessing_pipeline.highpass_spatial_filter.n_channel_taper}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.direction '${params.preprocessing.default_preprocessing_pipeline.highpass_spatial_filter.direction}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.apply_agc '${params.preprocessing.default_preprocessing_pipeline.highpass_spatial_filter.apply_agc}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.agc_window_length_s '${params.preprocessing.default_preprocessing_pipeline.highpass_spatial_filter.agc_window_length_s}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.highpass_butter_order '${params.preprocessing.default_preprocessing_pipeline.highpass_spatial_filter.highpass_butter_order}' \\
        --default_preprocessing_pipeline.highpass_spatial_filter.highpass_butter_wn '${params.preprocessing.default_preprocessing_pipeline.highpass_spatial_filter.highpass_butter_wn}' \\
        --motion_correction.compute '${params.preprocessing.motion_correction.compute}' \\
        --motion_correction.apply '${params.preprocessing.motion_correction.apply}' \\
        --motion_correction.preset '${params.preprocessing.motion_correction.preset}' \\
        --motion_correction.estimate_motion_kwargs.win_step_norm '${params.preprocessing.motion_correction.estimate_motion_kwargs.win_step_norm}' \\
        --motion_correction.estimate_motion_kwargs.win_scale_norm '${params.preprocessing.motion_correction.estimate_motion_kwargs.win_scale_norm}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir preprocessed_${meta.id}
    touch preprocessed_${meta.id}.json binary_${meta.id}.json preprocessedviz_${meta.id}.json data_process_preprocessing_${meta.id}.json
    """
}
