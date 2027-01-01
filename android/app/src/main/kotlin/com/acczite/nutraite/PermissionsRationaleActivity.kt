package com.acczite.nutraite

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast

/**
 * Displays the app's Health Connect permission explanation and
 * links directly to the full web Privacy Policy when invoked from Health Connect.
 */
class PermissionsRationaleActivity : Activity() {

    private val privacyPolicyUrl by lazy { getString(R.string.privacy_policy_url) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val brandPrimary = getColor(R.color.brand_primary)
        val warmIvory = Color.parseColor("#F7F8F1")
        val cardWhite = Color.parseColor("#FCFDF9")
        val cardBorder = Color.parseColor("#D5E3D7")
        val darkInk = Color.parseColor("#102C20")
        val mutedInk = Color.parseColor("#4B6356")

        fun dp(value: Int): Int = TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(warmIvory)
            fitsSystemWindows = true
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        }

        // Top brand-coloured header matching the app bar
        val appBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setBackgroundColor(brandPrimary)
            setPadding(dp(16), dp(14), dp(16), dp(14))
        }

        val closeBtn = TextView(this).apply {
            text = "Close"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(4), dp(16), dp(4))
            setOnClickListener { finish() }
        }

        val titleView = TextView(this).apply {
            text = "Privacy Policy"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 19f)
            typeface = Typeface.DEFAULT_BOLD
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }

        appBar.addView(titleView)
        appBar.addView(closeBtn)
        root.addView(appBar)

        val scrollView = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
        }

        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(16), dp(16), dp(24))
        }

        fun addCard(heading: String, body: String) {
            val card = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(dp(16), dp(16), dp(16), dp(16))
                background = GradientDrawable().apply {
                    setColor(cardWhite)
                    cornerRadius = dp(16).toFloat()
                    setStroke(dp(1), cardBorder)
                }
                val lp = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                )
                lp.bottomMargin = dp(12)
                layoutParams = lp
            }
            card.addView(TextView(this).apply {
                text = heading
                setTextColor(darkInk)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
                typeface = Typeface.DEFAULT_BOLD
            })
            card.addView(TextView(this).apply {
                text = body
                setTextColor(mutedInk)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
                setLineSpacing(dp(4).toFloat(), 1f)
                setPadding(0, dp(8), 0, 0)
            })
            content.addView(card)
        }

        addCard(
            "Health Connect & Steps Data",
            "${getString(R.string.app_name)} requests read-only access to your Steps count through Android Health Connect.\n\n" +
                "• What we access: Read-only daily step count (StepsRecord).\n" +
                "• How it is used: Displayed inside your Today's Goals progress on the member dashboard.\n" +
                "• Your control: You can decline or revoke Steps permission anytime in Health Connect settings."
        )

        addCard(
            "Privacy & Data Protection",
            "${getString(R.string.app_name)} / Acczite (operated by Bizunite Tech Ventures Pvt. Ltd.) protects your account and health information over encrypted HTTPS/TLS connections.\n\n" +
                "We do not sell, rent, or trade your personal or Health Connect step data to third parties or advertisers. For privacy inquiries, contact ${getString(R.string.support_email)}."
        )

        val openWebBtn = Button(this).apply {
            text = "Open Full Privacy Policy"
            isAllCaps = false
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(dp(16), dp(12), dp(16), dp(12))
            background = GradientDrawable().apply {
                setColor(brandPrimary)
                cornerRadius = dp(14).toFloat()
            }
            val lp = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            )
            lp.topMargin = dp(4)
            layoutParams = lp
            setOnClickListener {
                try {
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(privacyPolicyUrl))
                    startActivity(intent)
                } catch (_: ActivityNotFoundException) {
                    Toast.makeText(
                        this@PermissionsRationaleActivity,
                        "Visit $privacyPolicyUrl to view the online privacy policy.",
                        Toast.LENGTH_LONG
                    ).show()
                }
            }
        }
        content.addView(openWebBtn)

        scrollView.addView(content)
        root.addView(scrollView)
        setContentView(root)
    }
}
