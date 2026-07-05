import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/struct/aiSummaryClient.dart';
import 'package:budget/struct/aiSummaryHelper.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/util/showDatePicker.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class AISummaryPage extends StatefulWidget {
  const AISummaryPage({super.key});

  @override
  State<AISummaryPage> createState() => _AISummaryPageState();
}

class _AISummaryPageState extends State<AISummaryPage> {
  late DateTimeRange selectedRange;
  bool loading = false;
  String? summaryText;
  String? errorText;

  @override
  void initState() {
    super.initState();
    // Default to the current calendar month.
    final now = DateTime.now();
    selectedRange = DateTimeRange(
      start: DateTime(now.year, now.month, 1),
      end: DateTime(now.year, now.month + 1, 0),
    );
  }

  Future<void> selectDateRange() async {
    final DateTimeRangeOrAllTime picked = await showCustomDateRangePicker(
      context,
      DateTimeRangeOrAllTime(allTime: false, dateTimeRange: selectedRange),
    );
    if (picked.dateTimeRange != null) {
      setState(() {
        selectedRange = picked.dateTimeRange!;
      });
    }
  }

  Future<void> generate() async {
    setState(() {
      loading = true;
      summaryText = null;
      errorText = null;
    });
    try {
      final allWallets = Provider.of<AllWallets>(context, listen: false);
      final data = await getSpendingSummaryData(
        allWallets: allWallets,
        range: selectedRange,
      );
      if (data.isEmpty) {
        setState(() {
          loading = false;
          errorText = "ai-summary-no-data".tr();
        });
        return;
      }
      final promptData = buildSummaryPromptData(allWallets, data);
      final result = await generateSpendingSummary(promptData);
      if (!mounted) return;
      setState(() {
        loading = false;
        summaryText = result;
      });
    } on AISummaryException catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        errorText = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        errorText = e.toString();
      });
    }
  }

  String get rangeLabel {
    String fmt(DateTime d) => DateFormat.yMMMd().format(d);
    return "${fmt(selectedRange.start)}  –  ${fmt(selectedRange.end)}";
  }

  @override
  Widget build(BuildContext context) {
    return PageFramework(
      title: "ai-summary".tr(),
      dragDownToDismiss: true,
      listWidgets: [
        Padding(
          padding: const EdgeInsetsDirectional.only(
              start: 18, end: 18, top: 8, bottom: 4),
          child: TextFont(
            text: "ai-summary-description".tr(),
            fontSize: 15,
            maxLines: 5,
            textColor: getColor(context, "textLight"),
          ),
        ),

        // API key input (persisted to settings; the FAB/feature use the same key).
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 12, bottom: 4),
          child: TextInput(
            labelText: "ai-api-key".tr(),
            icon: appStateSettings["outlinedIcons"]
                ? Icons.key_outlined
                : Icons.key_rounded,
            obscureText: true,
            initialValue: appStateSettings["aiApiKey"] ?? "",
            onChanged: (value) {
              updateSettings("aiApiKey", value.trim(),
                  updateGlobalState: false);
            },
          ),
        ),

        // Date range selector.
        SettingsContainer(
          title: "date-range".tr(),
          description: rangeLabel,
          icon: appStateSettings["outlinedIcons"]
              ? Icons.date_range_outlined
              : Icons.date_range_rounded,
          onTap: selectDateRange,
        ),

        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 18, vertical: 12),
          child: Button(
            label: loading
                ? "ai-summary-generating".tr()
                : "generate-summary".tr(),
            onTap: () {
              if (!loading) generate();
            },
            disabled: loading,
            expandedLayout: true,
            icon: appStateSettings["outlinedIcons"]
                ? Icons.auto_awesome_outlined
                : Icons.auto_awesome_rounded,
          ),
        ),

        if (loading)
          const Padding(
            padding: EdgeInsetsDirectional.symmetric(vertical: 30),
            child: Center(child: CircularProgressIndicator()),
          ),

        if (errorText != null)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 18, vertical: 6),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsetsDirectional.all(16),
              decoration: BoxDecoration(
                color: getColor(context, "expenseAmount").withOpacity(0.12),
                borderRadius: BorderRadius.circular(15),
              ),
              child: TextFont(
                text: errorText!,
                fontSize: 15,
                maxLines: 10,
                textColor: getColor(context, "expenseAmount"),
              ),
            ),
          ),

        if (summaryText != null)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 18, vertical: 6),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsetsDirectional.all(18),
              decoration: BoxDecoration(
                color: getColor(context, "lightDarkAccentHeavyLight"),
                borderRadius: BorderRadius.circular(15),
              ),
              child: SelectableText(
                summaryText!,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: getColor(context, "black"),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
