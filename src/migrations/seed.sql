INSERT INTO courses (title, description, category, level, duration) VALUES
  ('AWS Cloud Practitioner', 'Master foundational cloud concepts, AWS services, pricing, and compliance models.', 'AWS', 'Beginner', '4 Weeks'),
  ('AWS Solutions Architect', 'Design distributed systems, high-availability architectures, and migration strategies.', 'AWS', 'Advanced', '8 Weeks'),
  ('Azure Administrator', 'Manage Azure identities, storage, virtual networking, and monitor resources.', 'Azure', 'Intermediate', '6 Weeks'),
  ('Azure DevOps Engineer', 'Implement CI/CD, infrastructure as code, and Azure Pipelines.', 'Azure', 'Advanced', '8 Weeks'),
  ('Google Cloud Engineer', 'Deploy applications, configure networking, and manage GCP resources.', 'GCP', 'Intermediate', '6 Weeks'),
  ('Docker & Kubernetes', 'Containerize apps, orchestrate with K8s, and build CI/CD pipelines.', 'DevOps', 'Advanced', '6 Weeks'),
  ('Terraform & IaC', 'Write infrastructure as code, manage state, and automate provisioning.', 'DevOps', 'Intermediate', '4 Weeks'),
  ('Cloud Security', 'Identity management, encryption, compliance, and threat detection in the cloud.', 'Security', 'Advanced', '6 Weeks')
ON CONFLICT DO NOTHING;
