class AssessmentStepMeta {
  final String title;
  const AssessmentStepMeta(this.title);
}

class AssessmentSystemGroup {
  final String key;
  final String title;
  final List<String> options;

  const AssessmentSystemGroup({
    required this.key,
    required this.title,
    required this.options,
  });
}

class AssessmentGoalOption {
  final String value;
  final String label;

  const AssessmentGoalOption({required this.value, required this.label});
}

class AssessmentFormConstants {
  AssessmentFormConstants._();

  static const List<AssessmentStepMeta> steps = [
    AssessmentStepMeta('Personal Details'),
    AssessmentStepMeta('Dietary & Goals'),
    AssessmentStepMeta('Lifestyle & Routine'),
    AssessmentStepMeta('Medical History'),
    AssessmentStepMeta('System-wise Review'),
  ];

  static const List<String> genderOptions = ['Male', 'Female', 'Other'];

  static const List<String> maritalStatusOptions = [
    'Single',
    'Married',
    'Divorced',
    'Widowed',
  ];

  static const List<String> dietTypeOptions = [
    'Vegetarian',
    'Eggetarian',
    'Non-vegetarian',
    'Vegan',
    'Gluten-free',
    'Lactose intolerant',
    'Other',
  ];

  static const List<String> dietaryHistoryFactors = [
    'Good Appetite',
    'Poor Appetite',
    'Food Allergy',
    'Frequent Outside Food',
    'Adequate Water Intake',
  ];

  static const List<AssessmentGoalOption> fitnessGoals = [
    AssessmentGoalOption(value: 'Weight loss', label: 'Weight Loss'),
    AssessmentGoalOption(value: 'Weight gain', label: 'Weight Gain'),
    AssessmentGoalOption(value: 'Muscle gain', label: 'Muscle Gain'),
    AssessmentGoalOption(
      value: 'Improve overall health',
      label: 'Improve Overall Health',
    ),
    AssessmentGoalOption(value: 'Other', label: 'Other'),
  ];

  static const List<String> stressLevels = [
    'Low',
    'Moderate',
    'High',
    'Very High',
  ];

  static const List<String> personalHistoryHabits = [
    'Vegetarian',
    'Mixed Diet',
    'Smoker',
    'Alcohol Consumption',
    'Tobacco Use',
    'Regular Exercise',
    'Sleep Disturbance',
  ];

  static const List<String> presentingComplaintOptions = [
    'Fever',
    'Cough',
    'Breathlessness',
    'Chest Pain',
    'Abdominal Pain',
    'Vomiting',
    'Diarrhea',
    'Weight Loss',
    'Other',
  ];

  static const List<String> pastMedicalHistoryOptions = [
    'Diabetes',
    'Hypertension',
    'Thyroid Disorder',
    'Asthma',
    'Tuberculosis',
    'Heart Disease',
    'Surgery/Hospitalization',
    'Other',
  ];

  static const List<String> clinicalConditionOptions = [
    'Obesity',
    'Underweight',
    'Pre pregnancy',
    'Pregnancy',
    'Lactation',
    'Post pregnancy weight gain',
    'Hypertension',
    'Heart attack',
    'Hypercholesterolemia',
    'Kidney stones',
    'Uric acid',
    'Diabetes',
    'PCOD',
    'Thyroid',
    'Anaemia',
    'Arthritis',
    'Menopause',
    'Migraine',
    'Acidity',
    'Peptic ulcer',
    'Constipation',
    'Irritable Bowel Syndrome',
    'IBD (Inflammatory Bowel Disease)',
    'Fatty liver',
    'Liver cirrhosis',
    'Piles',
    'Fissure',
    'Fistula',
    'Other',
  ];

  static const List<String> femaleHistoryOptions = [
    'Regular Menstrual Cycle',
    'Irregular Periods',
    'Menorrhagia',
    'Dysmenorrhea',
    'Menopause',
  ];

  static const List<AssessmentSystemGroup> systemWiseGroups = [
    AssessmentSystemGroup(
      key: 'generalSystem',
      title: 'General System',
      options: [
        'Fever',
        'Fatigue',
        'Loss of Appetite',
        'Weight Gain',
        'Weight Loss',
        'Night Sweats',
      ],
    ),
    AssessmentSystemGroup(
      key: 'dietaryHistory',
      title: 'Dietary History',
      options: [
        'Good Appetite',
        'Poor Appetite',
        'Food Allergy',
        'Frequent Outside Food',
        'Adequate Water Intake',
      ],
    ),
    AssessmentSystemGroup(
      key: 'cardiovascular',
      title: 'Cardiovascular System',
      options: [
        'Chest Pain',
        'Palpitations',
        'Swelling of Feet',
        'Breathlessness on Exertion',
        'Syncope (Fainting)',
      ],
    ),
    AssessmentSystemGroup(
      key: 'respiratory',
      title: 'Respiratory System',
      options: [
        'Cough',
        'Sputum Production',
        'Wheezing',
        'Shortness of Breath',
        'Hemoptysis (Blood in Sputum)',
      ],
    ),
    AssessmentSystemGroup(
      key: 'gastrointestinal',
      title: 'Gastrointestinal System',
      options: [
        'Nausea',
        'Vomiting',
        'Heartburn',
        'Constipation',
        'Diarrhea',
        'Abdominal Pain',
        'Bloating',
      ],
    ),
    AssessmentSystemGroup(
      key: 'genitourinary',
      title: 'Genitourinary System',
      options: [
        'Burning Micturition',
        'Increased Frequency',
        'Urgency',
        'Nocturia',
        'Hematuria',
      ],
    ),
    AssessmentSystemGroup(
      key: 'musculoskeletal',
      title: 'Musculoskeletal System',
      options: [
        'Joint Pain',
        'Joint Swelling',
        'Muscle Pain',
        'Back Pain',
        'Difficulty Walking',
      ],
    ),
    AssessmentSystemGroup(
      key: 'nervous',
      title: 'Nervous System',
      options: [
        'Headache',
        'Dizziness',
        'Seizures',
        'Weakness',
        'Numbness/Tingling',
        'Memory Problems',
      ],
    ),
    AssessmentSystemGroup(
      key: 'endocrine',
      title: 'Endocrine System',
      options: [
        'Excessive Thirst',
        'Excessive Hunger',
        'Excessive Urination',
        'Heat Intolerance',
        'Cold Intolerance',
      ],
    ),
    AssessmentSystemGroup(
      key: 'skinHair',
      title: 'Skin & Hair',
      options: [
        'Dry Skin',
        'Itching',
        'Hair Loss',
        'Rashes',
        'Pigmentation Changes',
      ],
    ),
    AssessmentSystemGroup(
      key: 'menstrualHistory',
      title: 'Menstrual History',
      options: [
        'Regular Cycle',
        'Irregular Cycle',
        'Scanty Flow',
        'Normal Flow',
        'Heavy Flow',
        'Clots',
        'Dysmenorrhea (painful periods)',
        'PMS symptoms',
        'Intermenstrual or post-coital bleeding',
        'Recent changes in menstrual pattern',
      ],
    ),
    AssessmentSystemGroup(
      key: 'obstetricHistory',
      title: 'Obstetric History (G-P-L-A)',
      options: [
        'Gravida (Total Pregnancies)',
        'Para (Births beyond gestational age)',
        'Living Children',
        'Abortions / Miscarriages',
      ],
    ),
    AssessmentSystemGroup(
      key: 'pregnancyRelatedHistory',
      title: 'Pregnancy-related History',
      options: [
        'Previous infertility or difficulty conceiving',
        'Previous ectopic pregnancy',
        'Gestational diabetes / hypertension',
        'Recurrent pregnancy loss',
        'Previous C-section or operative delivery',
        'Current pregnancy symptoms',
      ],
    ),
    AssessmentSystemGroup(
      key: 'menopauseHistory',
      title: 'Menopause History',
      options: [
        'Hot flushes / night sweats',
        'Vaginal dryness',
        'Sleep or mood changes',
        'Postmenopausal bleeding',
        'Hormone replacement therapy',
      ],
    ),
  ];
}
