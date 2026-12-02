// Remove duplicates, compute extensions and quality metrics (aind-ephys-postprocessing)
process EPHYS_POSTPROCESSING {
    tag 'postprocessing'
    label 'process_cpu'

    input:
    tuple val(meta), path(job), path(preprocessed), path(binary), path(motion), path(spikesorted)
    path session, stageAs: 'ecephys_session/*'   // the session's metadata files (data_description.json, ...)

    output:
    tuple val(meta), path('postprocessed_*', arity: '1'), emit: postprocessed
    tuple val(meta), path('data_process_postprocessing_*.json', arity: '0..*'), emit: data_process, topic: data_process   // gathered by EPHYS_METADATA
    tuple val(meta), path('postprocessing_*', arity: '0..*'), emit: metadata

    script:
    def binary_arg = binary ? "--binary ${[binary].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    def motion_arg = motion ? "--motion ${[motion].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running postprocessing.py..."
    postprocessing.py \\
        --session ecephys_session \\
        --job ${[job].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        --preprocessed ${[preprocessed].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${binary_arg} \\
        ${motion_arg} \\
        --spikesorted ${[spikesorted].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --use_motion_corrected '${params.postprocessing_use_motion_corrected}' \\
        --sparsity.method '${params.postprocessing_sparsity_method}' \\
        --sparsity.radius_um '${params.postprocessing_sparsity_radius_um}' \\
        --duplicate_threshold '${params.postprocessing_duplicate_threshold}' \\
        --return_in_uV '${params.postprocessing_return_in_uV}' \\
        --extensions.random_spikes.max_spikes_per_unit '${'random_spikes' in params.postprocessing_extensions ? params.postprocessing_random_spikes_max_spikes_per_unit : null}' \\
        --extensions.random_spikes.method '${'random_spikes' in params.postprocessing_extensions ? params.postprocessing_random_spikes_method : null}' \\
        --extensions.random_spikes.margin_size '${'random_spikes' in params.postprocessing_extensions ? params.postprocessing_random_spikes_margin_size : null}' \\
        --extensions.random_spikes.seed '${'random_spikes' in params.postprocessing_extensions ? params.postprocessing_random_spikes_seed : null}' \\
        --extensions.noise_levels.random_slices_kwargs.num_chunks_per_segment '${'noise_levels' in params.postprocessing_extensions ? params.postprocessing_noise_levels_num_chunks_per_segment : null}' \\
        --extensions.noise_levels.random_slices_kwargs.chunk_size '${'noise_levels' in params.postprocessing_extensions ? params.postprocessing_noise_levels_chunk_size : null}' \\
        --extensions.noise_levels.random_slices_kwargs.seed '${'noise_levels' in params.postprocessing_extensions ? params.postprocessing_noise_levels_seed : null}' \\
        --extensions.waveforms.ms_before '${'waveforms' in params.postprocessing_extensions ? params.postprocessing_waveforms_ms_before : null}' \\
        --extensions.waveforms.ms_after '${'waveforms' in params.postprocessing_extensions ? params.postprocessing_waveforms_ms_after : null}' \\
        --extensions.waveforms.dtype '${'waveforms' in params.postprocessing_extensions ? params.postprocessing_waveforms_dtype : null}' \\
        --extensions.template_similarity.method '${'template_similarity' in params.postprocessing_extensions ? params.postprocessing_template_similarity_method : null}' \\
        --extensions.correlograms.window_ms '${'correlograms' in params.postprocessing_extensions ? params.postprocessing_correlograms_window_ms : null}' \\
        --extensions.correlograms.bin_ms '${'correlograms' in params.postprocessing_extensions ? params.postprocessing_correlograms_bin_ms : null}' \\
        --extensions.isi_histograms.window_ms '${'isi_histograms' in params.postprocessing_extensions ? params.postprocessing_isi_histograms_window_ms : null}' \\
        --extensions.isi_histograms.bin_ms '${'isi_histograms' in params.postprocessing_extensions ? params.postprocessing_isi_histograms_bin_ms : null}' \\
        --extensions.unit_locations.method '${'unit_locations' in params.postprocessing_extensions ? params.postprocessing_unit_locations_method : null}' \\
        --extensions.spike_locations.method '${'spike_locations' in params.postprocessing_extensions ? params.postprocessing_spike_locations_method : null}' \\
        --extensions.template_metrics.upsampling_factor '${'template_metrics' in params.postprocessing_extensions ? params.postprocessing_template_metrics_upsampling_factor : null}' \\
        --extensions.template_metrics.include_multi_channel_metrics '${'template_metrics' in params.postprocessing_extensions ? params.postprocessing_template_metrics_include_multi_channel_metrics : null}' \\
        --extensions.principal_components.n_components '${'principal_components' in params.postprocessing_extensions ? params.postprocessing_principal_components_n_components : null}' \\
        --extensions.principal_components.mode '${'principal_components' in params.postprocessing_extensions ? params.postprocessing_principal_components_mode : null}' \\
        --extensions.principal_components.whiten '${'principal_components' in params.postprocessing_extensions ? params.postprocessing_principal_components_whiten : null}' \\
        --extensions.quality_metrics.metric_names ${'quality_metrics' in params.postprocessing_extensions ? (params.postprocessing_qm_metric_names?.join(' ') ?: 'null') : 'null'} \\
        --extensions.quality_metrics.metric_params.presence_ratio.bin_duration_s '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_presence_ratio_bin_duration_s : null}' \\
        --extensions.quality_metrics.metric_params.snr.method '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_snr_method : null}' \\
        --extensions.quality_metrics.metric_params.isi_violation.isi_threshold_ms '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_isi_violation_isi_threshold_ms : null}' \\
        --extensions.quality_metrics.metric_params.isi_violation.min_isi_ms '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_isi_violation_min_isi_ms : null}' \\
        --extensions.quality_metrics.metric_params.rp_violation.refractory_period_ms '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_rp_violation_refractory_period_ms : null}' \\
        --extensions.quality_metrics.metric_params.rp_violation.censored_period_ms '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_rp_violation_censored_period_ms : null}' \\
        --extensions.quality_metrics.metric_params.sliding_rp_violation.bin_size_ms '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_sliding_rp_violation_bin_size_ms : null}' \\
        --extensions.quality_metrics.metric_params.sliding_rp_violation.window_size_s '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_sliding_rp_violation_window_size_s : null}' \\
        --extensions.quality_metrics.metric_params.sliding_rp_violation.exclude_ref_period_below_ms '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_sliding_rp_violation_exclude_ref_period_below_ms : null}' \\
        --extensions.quality_metrics.metric_params.sliding_rp_violation.max_ref_period_ms '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_sliding_rp_violation_max_ref_period_ms : null}' \\
        --extensions.quality_metrics.metric_params.sliding_rp_violation.contamination_values '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_sliding_rp_violation_contamination_values : null}' \\
        --extensions.quality_metrics.metric_params.amplitude_cutoff.num_histogram_bins '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_amplitude_cutoff_num_histogram_bins : null}' \\
        --extensions.quality_metrics.metric_params.amplitude_cutoff.histogram_smoothing_value '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_amplitude_cutoff_histogram_smoothing_value : null}' \\
        --extensions.quality_metrics.metric_params.amplitude_cutoff.amplitudes_bins_min_ratio '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_amplitude_cutoff_amplitudes_bins_min_ratio : null}' \\
        --extensions.quality_metrics.metric_params.amplitude_cv.average_num_spikes_per_bin '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_amplitude_cv_average_num_spikes_per_bin : null}' \\
        --extensions.quality_metrics.metric_params.amplitude_cv.percentiles ${'quality_metrics' in params.postprocessing_extensions ? (params.postprocessing_qm_amplitude_cv_percentiles?.join(' ') ?: 'null') : 'null'} \\
        --extensions.quality_metrics.metric_params.amplitude_cv.min_num_bins '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_amplitude_cv_min_num_bins : null}' \\
        --extensions.quality_metrics.metric_params.amplitude_cv.amplitude_extension '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_amplitude_cv_amplitude_extension : null}' \\
        --extensions.quality_metrics.metric_params.noise_cutoff.high_quantile '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_noise_cutoff_high_quantile : null}' \\
        --extensions.quality_metrics.metric_params.noise_cutoff.low_quantile '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_noise_cutoff_low_quantile : null}' \\
        --extensions.quality_metrics.metric_params.noise_cutoff.n_bins '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_noise_cutoff_n_bins : null}' \\
        --extensions.quality_metrics.metric_params.sd_ratio.censored_period_ms '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_sd_ratio_censored_period_ms : null}' \\
        --extensions.quality_metrics.metric_params.sd_ratio.correct_for_drift '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_sd_ratio_correct_for_drift : null}' \\
        --extensions.quality_metrics.metric_params.sd_ratio.correct_for_template_itself '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_sd_ratio_correct_for_template_itself : null}' \\
        --extensions.quality_metrics.metric_params.firing_range.bin_size_s '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_firing_range_bin_size_s : null}' \\
        --extensions.quality_metrics.metric_params.firing_range.percentiles ${'quality_metrics' in params.postprocessing_extensions ? (params.postprocessing_qm_firing_range_percentiles?.join(' ') ?: 'null') : 'null'} \\
        --extensions.quality_metrics.metric_params.nearest_neighbor.max_spikes '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_nearest_neighbor_max_spikes : null}' \\
        --extensions.quality_metrics.metric_params.nearest_neighbor.n_neighbors '${'quality_metrics' in params.postprocessing_extensions ? params.postprocessing_qm_nearest_neighbor_n_neighbors : null}' \\
        --extensions.quality_metrics.metric_params.silhouette.method ${'quality_metrics' in params.postprocessing_extensions ? (params.postprocessing_qm_silhouette_method?.join(' ') ?: 'null') : 'null'}

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "postprocessed_${meta.id}.zarr"
    touch "data_process_postprocessing_${meta.id}.json"
    """
}
