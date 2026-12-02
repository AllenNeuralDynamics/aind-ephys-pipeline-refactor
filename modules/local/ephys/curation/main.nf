// QC thresholds and UnitRefine/Bombcell unit classification (aind-ephys-curation)
process EPHYS_CURATION {
    tag 'curation'
    label 'process_cpu'

    input:
    tuple val(meta), val(postprocessed)   // the analyzer's location (read in place, not staged)

    output:
    tuple val(meta), path('unit_labels_*.csv', arity: '0..*'), emit: unit_labels
    tuple val(meta), path('curation_*.json', arity: '0..*'), emit: curation
    tuple val(meta), path('curated_*', type: 'dir', arity: '0..*'), emit: curated   // curated sorting + curation.json
    tuple val(meta), path('unit_merges_*.json', arity: '0..*'), emit: merges
    tuple val(meta), path('{qc_*.npy,unit_classifier_*.csv}', arity: '0..*'), emit: mock
    tuple val(meta), path('data_process_curation_*.json', arity: '0..*'), emit: data_process, topic: data_process   // gathered by EPHYS_METADATA

    script:
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running curation.py..."
    curation.py \\
        --postprocessed '${postprocessed}' \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --qc_thresholds.rp_contamination.less '${params.curation_qc_thresholds_rp_contamination_less}' \\
        --qc_thresholds.presence_ratio.greater '${params.curation_qc_thresholds_presence_ratio_greater}' \\
        --qc_thresholds.amplitude_cutoff.less '${params.curation_qc_thresholds_amplitude_cutoff_less}' \\
        --unitrefine.noise_neural_classifier '${params.curation_unitrefine_noise_neural_classifier}' \\
        --unitrefine.sua_mua_classifier '${params.curation_unitrefine_sua_mua_classifier}' \\
        --bombcell.noise.num_positive_peaks.greater '${params.curation_bombcell_noise_num_positive_peaks_greater}' \\
        --bombcell.noise.num_positive_peaks.less '${params.curation_bombcell_noise_num_positive_peaks_less}' \\
        --bombcell.noise.num_negative_peaks.greater '${params.curation_bombcell_noise_num_negative_peaks_greater}' \\
        --bombcell.noise.num_negative_peaks.less '${params.curation_bombcell_noise_num_negative_peaks_less}' \\
        --bombcell.noise.peak_to_trough_duration.greater '${params.curation_bombcell_noise_peak_to_trough_duration_greater}' \\
        --bombcell.noise.peak_to_trough_duration.less '${params.curation_bombcell_noise_peak_to_trough_duration_less}' \\
        --bombcell.noise.waveform_baseline_flatness.greater '${params.curation_bombcell_noise_waveform_baseline_flatness_greater}' \\
        --bombcell.noise.waveform_baseline_flatness.less '${params.curation_bombcell_noise_waveform_baseline_flatness_less}' \\
        --bombcell.noise.peak_after_to_trough_ratio.greater '${params.curation_bombcell_noise_peak_after_to_trough_ratio_greater}' \\
        --bombcell.noise.peak_after_to_trough_ratio.less '${params.curation_bombcell_noise_peak_after_to_trough_ratio_less}' \\
        --bombcell.noise.exp_decay.greater '${params.curation_bombcell_noise_exp_decay_greater}' \\
        --bombcell.noise.exp_decay.less '${params.curation_bombcell_noise_exp_decay_less}' \\
        --bombcell.mua.amplitude_median.greater '${params.curation_bombcell_mua_amplitude_median_greater}' \\
        --bombcell.mua.amplitude_median.less '${params.curation_bombcell_mua_amplitude_median_less}' \\
        --bombcell.mua.amplitude_median.abs '${params.curation_bombcell_mua_amplitude_median_abs}' \\
        --bombcell.mua.snr.greater '${params.curation_bombcell_mua_snr_greater}' \\
        --bombcell.mua.snr.less '${params.curation_bombcell_mua_snr_less}' \\
        --bombcell.mua.amplitude_cutoff.greater '${params.curation_bombcell_mua_amplitude_cutoff_greater}' \\
        --bombcell.mua.amplitude_cutoff.less '${params.curation_bombcell_mua_amplitude_cutoff_less}' \\
        --bombcell.mua.num_spikes.greater '${params.curation_bombcell_mua_num_spikes_greater}' \\
        --bombcell.mua.num_spikes.less '${params.curation_bombcell_mua_num_spikes_less}' \\
        --bombcell.mua.rp_contamination.greater '${params.curation_bombcell_mua_rp_contamination_greater}' \\
        --bombcell.mua.rp_contamination.less '${params.curation_bombcell_mua_rp_contamination_less}' \\
        --bombcell.mua.presence_ratio.greater '${params.curation_bombcell_mua_presence_ratio_greater}' \\
        --bombcell.mua.presence_ratio.less '${params.curation_bombcell_mua_presence_ratio_less}' \\
        --bombcell.mua.drift_ptp.greater '${params.curation_bombcell_mua_drift_ptp_greater}' \\
        --bombcell.mua.drift_ptp.less '${params.curation_bombcell_mua_drift_ptp_less}' \\
        --bombcell.non-somatic.peak_before_to_trough_ratio.greater '${params.curation_bombcell_non_somatic_peak_before_to_trough_ratio_greater}' \\
        --bombcell.non-somatic.peak_before_to_trough_ratio.less '${params.curation_bombcell_non_somatic_peak_before_to_trough_ratio_less}' \\
        --bombcell.non-somatic.peak_before_width.greater '${params.curation_bombcell_non_somatic_peak_before_width_greater}' \\
        --bombcell.non-somatic.peak_before_width.less '${params.curation_bombcell_non_somatic_peak_before_width_less}' \\
        --bombcell.non-somatic.trough_width.greater '${params.curation_bombcell_non_somatic_trough_width_greater}' \\
        --bombcell.non-somatic.trough_width.less '${params.curation_bombcell_non_somatic_trough_width_less}' \\
        --bombcell.non-somatic.peak_before_to_peak_after_ratio.greater '${params.curation_bombcell_non_somatic_peak_before_to_peak_after_ratio_greater}' \\
        --bombcell.non-somatic.peak_before_to_peak_after_ratio.less '${params.curation_bombcell_non_somatic_peak_before_to_peak_after_ratio_less}' \\
        --bombcell.non-somatic.main_peak_to_trough_ratio.greater '${params.curation_bombcell_non_somatic_main_peak_to_trough_ratio_greater}' \\
        --bombcell.non-somatic.main_peak_to_trough_ratio.less '${params.curation_bombcell_non_somatic_main_peak_to_trough_ratio_less}' \\
        --noise_strategy '${params.curation_noise_strategy}' \\
        --slay.template_similarity.templates_diff '${params.curation_slay_template_similarity_templates_diff}' \\
        --slay.slay.k1 '${params.curation_slay_slay_k1}' \\
        --slay.slay.k2 '${params.curation_slay_slay_k2}' \\
        --slay.slay.slay_threshold '${params.curation_slay_slay_slay_threshold}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "curated_${meta.id}"
    touch "curated_${meta.id}/curation.json" "unit_labels_${meta.id}.csv" "curation_${meta.id}.json" "unit_merges_${meta.id}.json" "data_process_curation_${meta.id}.json"
    """
}
