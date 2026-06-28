import nodemailer from 'nodemailer'

export async function sendVerificationEmail(email, name, token) {
  const transporter = nodemailer.createTransport({
    host: process.env.SMTP_HOST,
    port: parseInt(process.env.SMTP_PORT),
    secure: process.env.SMTP_PORT === '465',
    auth: {
      user: process.env.SMTP_USER,
      pass: process.env.SMTP_PASS,
    },
  })

  const verificationUrl = `${process.env.CORS_ORIGIN}/verify-email?token=${token}`

  await transporter.sendMail({
    from: process.env.EMAIL_FROM,
    to: email,
    subject: 'Verify your email - GIGI Cloud Academy',
    html: `
      <h1>Welcome to GIGI Cloud Academy!</h1>
      <p>Hi <strong>${name}</strong>,</p>
      <p>Please verify your email by clicking the link below:</p>
      <p><a href="${verificationUrl}">${verificationUrl}</a></p>
      <p>This link expires in 24 hours.</p>
    `,
  })
}
